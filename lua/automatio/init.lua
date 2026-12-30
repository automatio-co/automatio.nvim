local api = require('automatio.api')
local config = require('automatio.config')

local LONGEST_GOAL = 25000 -- what the API takes
local LONGEST_PAUSE_MS = 60000
local SHOWN_JOBS = 30
local STATUS = {
  running = 'working',
  awaiting_input = 'needs an answer from you',
  completed = 'done',
  failed = 'failed',
  cancelled = 'stopped',
}

local M = {}

---@type table<string, string> job id to title, of the tasks this Neovim follows
local followed = {}

---@param message string
---@param level? integer
local function tell(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = 'Automatio' })
end

---@param err automatio.Error
local function tell_error(err)
  tell(err.message, vim.log.levels.ERROR)
end

---@param job_id string
local function chat_url(job_id)
  return config.options.base_url .. '/chat/' .. vim.uri_encode(job_id)
end

---@param options? automatio.Options
function M.setup(options)
  config.set(options)
end

---Shows Markdown in a buffer of its own. The cursor stays where it is unless `focus` is set.
---@param name string
---@param text string
---@param focus? boolean
local function show(name, text, focus)
  name = 'automatio://' .. name
  local buffer = vim.fn.bufnr('^' .. vim.fn.escape(name, '^$.*[]~\\?{},') .. '$')
  if buffer == -1 then
    buffer = vim.api.nvim_create_buf(true, true)
    vim.api.nvim_buf_set_name(buffer, name)
  end
  vim.bo[buffer].modifiable = true
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, vim.split(text, '\r?\n'))
  vim.bo[buffer].filetype = 'markdown'
  vim.bo[buffer].modified = false

  local open = config.options.open
  local window = vim.fn.bufwinid(buffer)
  if window ~= -1 then
    if focus then
      vim.api.nvim_set_current_win(window)
    end
  elseif open == 'tab' then
    local here = vim.api.nvim_get_current_tabpage()
    vim.cmd.tabnew()
    vim.api.nvim_win_set_buf(0, buffer)
    if not focus then
      vim.api.nvim_set_current_tabpage(here)
    end
  elseif open ~= 'none' or focus then
    vim.api.nvim_open_win(buffer, focus or false, { split = open == 'vsplit' and 'right' or 'below' })
  end
end

---@param job automatio.Job
---@param title string
---@return string
local function result_text(job, title)
  local parts = { '# ' .. title }
  if job.resultWithheld then
    parts[#parts + 1] = 'Automatio does not hand this result to other apps.'
  elseif job.result and vim.trim(job.result) ~= '' then
    parts[#parts + 1] = vim.trim(job.result)
  else
    parts[#parts + 1] = 'There is no written result.'
  end
  if job.status ~= 'completed' then
    parts[#parts + 1] = 'This task ' .. (job.status == 'awaiting_input' and '' or 'is ') .. STATUS[job.status] .. '.'
  end
  parts[#parts + 1] = 'Open the task: ' .. chat_url(job.jobId)
  return table.concat(parts, '\n\n') .. '\n'
end

---Asks for the task until it is over, then shows its result.
---@param job_id string
---@param title string
local function follow(job_id, title)
  if followed[job_id] then
    return
  end
  followed[job_id] = title
  local failures = 0

  local function ask()
    api.call('/api/v1/agent/' .. vim.uri_encode(job_id), nil, function(err, job)
      if job and job.status ~= 'running' then
        followed[job_id] = nil
        show(job_id, result_text(job, title))
        vim.cmd.redrawstatus()
        local said = job.status == 'completed' and 'Automatio is done' or 'Automatio, task ' .. (STATUS[job.status] or job.status)
        return tell(said .. ': ' .. title)
      end
      if err and not err.passing then
        followed[job_id] = nil
        return tell_error(err)
      end
      if err and failures == 0 then
        tell(err.message .. ' Your task goes on, and Automatio is asked again.', vim.log.levels.WARN)
      end
      failures = err and failures + 1 or 0
      vim.defer_fn(ask, math.min(config.options.poll_ms * 2 ^ failures, LONGEST_PAUSE_MS))
    end)
  end
  ask()
end

---@param question string
---@param lines? string[] Lines of a buffer that go with the question
---@param filetype? string
---@return string
local function goal_of(question, lines, filetype)
  if not lines then
    return question
  end
  local text = table.concat(lines, '\n')
  local fence = '```'
  while text:find(fence, 1, true) do
    fence = fence .. '`'
  end
  return ('%s\n\nThe text this is about:\n\n%s%s\n%s\n%s'):format(question, fence, filetype or '', text, fence)
end

---Starts a task. The result opens when it is there.
---@param question? string Without one, Neovim asks for it
---@param lines? string[]
---@param filetype? string
function M.ask(question, lines, filetype)
  question = vim.trim(question or '')
  if question == '' then
    vim.ui.input({ prompt = lines and 'What should Automatio do with these lines? ' or 'Ask Automatio: ' }, function(typed)
      if typed and vim.trim(typed) ~= '' then
        M.ask(typed, lines, filetype)
      end
    end)
    return
  end

  local goal = goal_of(question, lines, filetype)
  if vim.fn.strchars(goal) > LONGEST_GOAL then
    return tell_error({ message = 'This is too long for one task. Choose fewer lines.', passing = false })
  end
  local title = vim.fn.strcharpart(question:gsub('%s+', ' '), 0, 100)
  -- The same key on a second try never starts a second task.
  local request = { goal = goal, idempotencyKey = ('nvim-%x-%s'):format(vim.uv.hrtime(), vim.fn.sha256(goal):sub(1, 24)) }
  local function start(is_retry)
    api.call('/api/v1/agent', request, function(err, job)
      if job then
        tell('Automatio is working on: ' .. title)
        follow(job.jobId, title)
      elseif err.passing and not is_retry then
        vim.defer_fn(function()
          start(true)
        end, config.options.poll_ms)
      else
        tell_error(err)
      end
    end)
  end
  start(false)
end

---Lists the newest tasks of your account. The chosen one opens, or is followed when it still runs.
function M.tasks()
  api.call('/api/v1/agent/jobs?limit=' .. SHOWN_JOBS, nil, function(err, answer)
    if err then
      return tell_error(err)
    end
    local jobs = answer.jobs or {}
    if #jobs == 0 then
      return tell('You have no tasks yet. Start one with :Automatio ask')
    end
    vim.ui.select(jobs, {
      prompt = 'Automatio tasks',
      format_item = function(job)
        return ('%s (%s)'):format(job.title or 'Untitled task', STATUS[job.status] or job.status)
      end,
    }, function(chosen)
      if not chosen then
        return
      end
      local title = chosen.title or 'Untitled task'
      if chosen.status == 'running' then
        tell('Automatio is working on: ' .. title)
        return follow(chosen.jobId, title)
      end
      api.call('/api/v1/agent/' .. vim.uri_encode(chosen.jobId), nil, function(job_err, job)
        if job_err then
          return tell_error(job_err)
        end
        show(chosen.jobId, result_text(job, title), true)
      end)
    end)
  end)
end

---@param query string
function M.search(query)
  api.tool('web_search', { query = query }, function(err, answer)
    if err then
      return tell_error(err)
    end
    local results = answer.data and answer.data.results or {}
    if #results == 0 then
      return tell('Nothing found. Try other words.')
    end
    local parts = { '# ' .. query }
    for _, hit in ipairs(results) do
      parts[#parts + 1] = ('## %s\n\n<%s>\n\n%s'):format(hit.title or hit.url, hit.url, hit.description or '')
    end
    show('search/' .. query, vim.trim(table.concat(parts, '\n\n')), true)
  end)
end

---@param url string
function M.read(url)
  if not url:match('^%a[%w+.-]*://') then
    url = 'https://' .. url
  end
  api.tool('web_read_url', { url = url }, function(err, answer)
    if err then
      return tell_error(err)
    end
    local page = answer.data or {}
    if vim.trim(page.content or '') == '' then
      return tell('This page has no text that can be read.', vim.log.levels.WARN)
    end
    show('page/' .. url, ('# %s\n\n<%s>\n\n%s'):format(page.title or url, url, vim.trim(page.content)), true)
  end)
end

---For your statusline: empty when nothing runs.
---@return string
function M.status()
  local count = vim.tbl_count(followed)
  return count == 0 and '' or ('Automatio: %d working'):format(count)
end

return M
