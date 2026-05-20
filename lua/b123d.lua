local M = {}

local config = {
  cmd = "b123d-server",
  open_cmd = "kde-open",
  default_args = {},
  split = "botright",
  height = 15,
}

local state = {
  job_id = nil,
  entrypoint = nil,
  extra_args = {},
  buf = nil,
  win = nil,
  stopping = false,
  restarting = false,
  opened_url = false,
}

function M.setup(opts)
  config = vim.tbl_deep_extend("force", config, opts or {})
end

local function get_buf()
  if state.buf and vim.api.nvim_buf_is_valid(state.buf) then
    return state.buf
  end
  state.buf = vim.api.nvim_create_buf(false, true)
  vim.bo[state.buf].buftype = "nofile"
  vim.bo[state.buf].bufhidden = "hide"
  vim.bo[state.buf].swapfile = false
  vim.api.nvim_buf_set_name(state.buf, "b123d://log")
  return state.buf
end

local function scroll_to_bottom()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    local count = vim.api.nvim_buf_line_count(state.buf)
    vim.api.nvim_win_set_cursor(state.win, { count, 0 })
  end
end

local function append_output(data)
  if not data or (#data == 1 and data[1] == "") then
    return
  end
  local buf = get_buf()
  local count = vim.api.nvim_buf_line_count(buf)
  local last = vim.api.nvim_buf_get_lines(buf, count - 1, count, false)[1] or ""
  data[1] = last .. data[1]
  vim.api.nvim_buf_set_lines(buf, count - 1, count, false, data)
  scroll_to_bottom()
end

local function try_open_url(data)
  if state.opened_url then
    return
  end
  for _, line in ipairs(data) do
    local url = line:match("(https?://%S+)")
    if url then
      state.opened_url = true
      vim.fn.jobstart({ config.open_cmd, url }, { detach = true })
      return
    end
  end
end

local function on_stdout(_, data)
  vim.schedule(function()
    try_open_url(data)
    for _, line in ipairs(data) do
      local msg = line:match("^ERROR:(.+)")
      if msg then
        vim.notify("b123d: " .. msg, vim.log.levels.ERROR)
      end
    end
    append_output(data)
  end)
end

local function on_stderr(_, data)
  vim.schedule(function()
    append_output(data)
  end)
end

local function on_exit(_, code)
  vim.schedule(function()
    state.job_id = nil
    if state.restarting then
      state.restarting = false
      append_output({ "", "--- restarting ---", "" })
      M.start(state.entrypoint, state.extra_args)
    elseif state.stopping then
      state.stopping = false
      append_output({ "", "--- server stopped ---" })
      vim.notify("b123d-server stopped", vim.log.levels.INFO)
    else
      append_output({ "", "--- server exited (code " .. code .. ") ---" })
      vim.notify(
        "b123d-server exited (code " .. code .. ")",
        code == 0 and vim.log.levels.INFO or vim.log.levels.WARN
      )
    end
  end)
end

function M.start(entrypoint, extra_args)
  if state.job_id then
    vim.notify("b123d-server is already running (use :B123dRestart to restart)", vim.log.levels.WARN)
    return
  end

  if not entrypoint or entrypoint == "" then
    vim.notify("Usage: :B123dStart <file.py> [args...]", vim.log.levels.ERROR)
    return
  end

  state.entrypoint = entrypoint
  state.extra_args = extra_args or {}
  state.opened_url = false

  local cmd = { config.cmd, entrypoint }
  vim.list_extend(cmd, config.default_args)
  vim.list_extend(cmd, state.extra_args)

  local buf = get_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
    "--- b123d-server: " .. entrypoint .. " ---",
    "",
  })

  state.job_id = vim.fn.jobstart(cmd, {
    env = { PYTHONUNBUFFERED = "1" },
    on_stdout = on_stdout,
    on_stderr = on_stderr,
    on_exit = on_exit,
  })

  if state.job_id <= 0 then
    state.job_id = nil
    vim.notify("Failed to start b123d-server (is '" .. config.cmd .. "' in PATH?)", vim.log.levels.ERROR)
    return
  end

  vim.notify("b123d-server started: " .. entrypoint, vim.log.levels.INFO)
end

function M.stop()
  if not state.job_id then
    vim.notify("b123d-server is not running", vim.log.levels.WARN)
    return
  end
  state.stopping = true
  vim.fn.jobstop(state.job_id)
end

function M.restart()
  if not state.entrypoint then
    vim.notify("No previous entrypoint — use :B123dStart <file.py>", vim.log.levels.ERROR)
    return
  end

  if state.job_id then
    state.restarting = true
    vim.fn.jobstop(state.job_id)
  else
    M.start(state.entrypoint, state.extra_args)
  end
end

function M.log()
  local buf = get_buf()

  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, false)
    state.win = nil
    return
  end

  vim.cmd(config.split .. " " .. config.height .. "split")
  state.win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(state.win, buf)
  vim.wo[state.win].number = false
  vim.wo[state.win].relativenumber = false
  vim.wo[state.win].signcolumn = "no"
  vim.wo[state.win].winfixheight = true

  local count = vim.api.nvim_buf_line_count(buf)
  if count > 0 then
    vim.api.nvim_win_set_cursor(state.win, { count, 0 })
  end
end

function M.is_running()
  return state.job_id ~= nil
end

function M.status()
  if state.job_id then
    return "b123d: " .. (state.entrypoint or "?")
  end
  return ""
end

return M
