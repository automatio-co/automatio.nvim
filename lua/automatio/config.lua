---@class automatio.Options
---@field api_key? string|string[]|fun(): string? The API key, a command that prints it, or a function that returns it. Default: $AUTOMATIO_API_KEY
---@field open? 'split'|'vsplit'|'tab'|'none' Where a result opens. 'none' only tells you that it is there.
---@field poll_ms? integer How often a running task is asked for
---@field base_url? string

local M = {}

---@type automatio.Options
M.options = { open = 'split', poll_ms = 4000, base_url = 'https://automatio.ai' }

---@param options? automatio.Options
function M.set(options)
  M.options = vim.tbl_extend('force', M.options, options or {})
end

---@return string? key
function M.key()
  local source = M.options.api_key or vim.env.AUTOMATIO_API_KEY
  if type(source) == 'function' then
    source = source()
  elseif type(source) == 'table' then
    local done = vim.system(source, { text = true }):wait()
    source = done.code == 0 and done.stdout or nil
  end
  source = vim.trim(source or '')
  return source ~= '' and source or nil
end

return M
