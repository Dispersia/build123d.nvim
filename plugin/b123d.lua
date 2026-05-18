vim.api.nvim_create_user_command("B123dStart", function(opts)
  local entrypoint = opts.fargs[1]
  local extra_args = {}
  if entrypoint then
    extra_args = { unpack(opts.fargs, 2) }
  else
    local file = vim.api.nvim_buf_get_name(0)
    if file == "" or not file:match("%.py$") then
      vim.notify("Current buffer is not a .py file — pass a file explicitly", vim.log.levels.ERROR)
      return
    end
    entrypoint = file
  end
  require("b123d").start(entrypoint, extra_args)
end, {
  nargs = "*",
  complete = "file",
  desc = "Start b123d-server (defaults to current .py file)",
})

vim.api.nvim_create_user_command("B123dStop", function()
  require("b123d").stop()
end, {
  desc = "Stop b123d-server",
})

vim.api.nvim_create_user_command("B123dRestart", function()
  require("b123d").restart()
end, {
  desc = "Restart b123d-server with the previous entrypoint",
})

vim.api.nvim_create_user_command("B123dLog", function()
  require("b123d").log()
end, {
  desc = "Toggle the b123d-server log window",
})

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("b123d", { clear = true }),
  callback = function()
    if require("b123d").is_running() then
      require("b123d").stop()
    end
  end,
})
