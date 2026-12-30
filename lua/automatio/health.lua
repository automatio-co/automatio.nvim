local M = {}

function M.check()
  local health = vim.health
  health.start('automatio')

  if vim.fn.has('nvim-0.10') == 1 then
    health.ok('Neovim is new enough')
  else
    health.error('Neovim 0.10 or newer is needed')
    return
  end

  if vim.fn.executable('curl') == 1 then
    health.ok('curl is there')
  else
    health.error('The program curl is missing')
    return
  end

  if not require('automatio.config').key() then
    health.error('There is no API key', { 'See :help automatio-key' })
    return
  end

  local err, answer
  require('automatio.api').call('/api/v1/me', nil, function(call_err, call_answer)
    err, answer = call_err, call_answer
  end)
  vim.wait(20000, function()
    return err ~= nil or answer ~= nil
  end, 50)
  if answer then
    health.ok('Automatio accepts your API key')
  else
    health.error(err and err.message or 'Automatio did not answer')
  end
end

return M
