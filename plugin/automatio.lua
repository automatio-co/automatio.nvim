if vim.g.loaded_automatio then
  return
end
vim.g.loaded_automatio = true

if vim.fn.has('nvim-0.10') == 0 then
  vim.notify('automatio.nvim needs Neovim 0.10 or newer', vim.log.levels.ERROR)
  return
end

local subcommands = {
  ask = function(text, args)
    local lines
    if args.range > 0 then
      lines = vim.api.nvim_buf_get_lines(0, args.line1 - 1, args.line2, false)
    end
    require('automatio').ask(text, lines, vim.bo.filetype)
  end,
  tasks = function()
    require('automatio').tasks()
  end,
  search = function(text)
    require('automatio').search(text)
  end,
  read = function(text)
    require('automatio').read(text)
  end,
}
local NEEDS_TEXT = { search = 'the words to look for', read = 'a web address' }

vim.api.nvim_create_user_command('Automatio', function(args)
  local name, text = args.args:match('^%s*(%S+)%s*(.-)%s*$')
  local run = subcommands[name]
  if not run then
    return vim.notify(('Automatio has no command "%s". It has: ask, read, search, tasks.'):format(name), vim.log.levels.ERROR)
  end
  if text == '' and NEEDS_TEXT[name] then
    return vim.notify((':Automatio %s needs %s.'):format(name, NEEDS_TEXT[name]), vim.log.levels.ERROR)
  end
  run(text, args)
end, {
  nargs = '+',
  range = true,
  desc = 'Give the Automatio agent a task, search the web or read a page',
  complete = function(lead, line)
    if line:match('Automatio%s+%S*$') then
      return vim.tbl_filter(function(name)
        return vim.startswith(name, lead)
      end, { 'ask', 'read', 'search', 'tasks' })
    end
  end,
})
