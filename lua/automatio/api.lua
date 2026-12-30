local config = require('automatio.config')

---@class automatio.Error
---@field message string
---@field passing boolean The same call can work a moment later

---@class automatio.Job
---@field jobId string
---@field status 'running'|'awaiting_input'|'completed'|'failed'|'cancelled'
---@field title? string
---@field result? string
---@field resultWithheld? string

local M = {}

---@param text string
local function quoted(text)
  return '"' .. text:gsub('[\\"]', '\\%0'):gsub('\n', '\\n'):gsub('\r', '\\r'):gsub('\t', '\\t') .. '"'
end

---@return automatio.Error
local function refused(status, answer)
  local said = type(answer) == 'table' and answer.error
  said = type(said) == 'string' and said or ('Automatio answered with status %d.'):format(status)
  local remedy = type(answer) == 'table' and answer.remedy
  local action = type(remedy) == 'table' and remedy.action
  if type(action) == 'string' then
    said = said:gsub('[.!]?$', '. ', 1) .. action
  end
  return { message = said, passing = status == 429 or status >= 500 }
end

---The key goes to curl through its standard input, so that it is not in the process list.
---@param path string
---@param body? table
---@param done fun(err?: automatio.Error, answer?: table)
function M.call(path, body, done)
  done = vim.schedule_wrap(done)
  local key = config.key()
  if not key then
    return done({ message = 'Set your API key first, see :help automatio-key', passing = false })
  end
  local lines = {
    'url = ' .. quoted(config.options.base_url .. path),
    'header = ' .. quoted('Authorization: Bearer ' .. key),
    'header = "Content-Type: application/json"',
    'header = "Expect:"',
    'write-out = "\\n%{http_code}"',
    'max-time = 90',
    'silent',
  }
  if body then
    lines[#lines + 1] = 'data-raw = ' .. quoted(vim.json.encode(body))
  end
  -- -q comes first: a ~/.curlrc of the user does not change these calls.
  local ok = pcall(vim.system, { 'curl', '-q', '--config', '-' }, { stdin = lines, text = true }, function(out)
    if out.code ~= 0 then
      local slow = out.code == 28
      local message = slow and 'Automatio took too long to answer. Try again.'
        or 'Could not reach Automatio. Check your internet connection.'
      return done({ message = message, passing = true })
    end
    local text, status = out.stdout:match('^(.*)\n(%d+)$')
    status = tonumber(status) or 0
    local read, answer = pcall(vim.json.decode, text, { luanil = { object = true, array = true } })
    if status < 200 or status > 299 then
      return done(refused(status, read and answer))
    end
    if not read or type(answer) ~= 'table' then
      return done({ message = 'Automatio sent an answer that could not be read. Try again.', passing = true })
    end
    done(nil, answer)
  end)
  if not ok then
    done({ message = 'The program curl is missing. Install it, then try again.', passing = false })
  end
end

---@param name string
---@param input table
---@param done fun(err?: automatio.Error, answer?: table)
function M.tool(name, input, done)
  M.call('/api/v1/tools/' .. name, input, function(err, answer)
    if answer and answer._storedFull then
      err = { message = 'This page is too long to be handed over whole. Ask a question about it instead.', passing = false }
    elseif answer and type(answer.error) == 'string' then
      err = { message = answer.error, passing = false }
    end
    done(err, not err and answer or nil)
  end)
end

return M
