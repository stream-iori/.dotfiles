local M = {}

local timer

local function file_path(buf)
  if not vim.api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then
    return
  end
  local path = vim.api.nvim_buf_get_name(buf)
  if path ~= "" and not path:match("^%a[%w+.-]*://") then
    return path
  end
end

local function fingerprint(path)
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" then
    return
  end
  local file = io.open(path, "rb")
  if not file then
    return
  end
  local contents = file:read("*a")
  file:close()
  return contents and vim.fn.sha256(contents)
end

local function remember_disk_version(buf)
  local path = file_path(buf)
  local hash = path and fingerprint(path)
  if hash then
    vim.b[buf].disk_reload_version = { path = path, hash = hash }
  end
end

local function stop_timer()
  if timer then
    timer:close()
    timer = nil
  end
end

function M.setup()
  stop_timer()
  local group = vim.api.nvim_create_augroup("disk-reload", { clear = true })

  -- Hash the actual file bytes after reading or saving, including on autoread.
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
    group = group,
    callback = function(event)
      remember_disk_version(event.buf)
    end,
  })
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and not vim.bo[buf].modified then
      remember_disk_version(buf)
    end
  end

  vim.api.nvim_create_autocmd("FileChangedShell", {
    group = group,
    callback = function(event)
      local path = file_path(event.buf)
      if not path then
        vim.v.fcs_choice = "ask"
        return
      end
      local name = vim.fn.fnamemodify(path, ":~:.")
      if vim.v.fcs_reason == "deleted" then
        vim.schedule(function()
          vim.notify("File deleted on disk: " .. name, vim.log.levels.WARN)
        end)
      elseif vim.v.fcs_reason == "changed" then
        vim.v.fcs_choice = "reload"
      elseif vim.v.fcs_reason == "conflict" then
        -- A timestamp-only change can also be a conflict. Compare content before replacing unsaved edits.
        local previous = vim.b[event.buf].disk_reload_version
        local current = fingerprint(path)
        if not previous or previous.path ~= path or not current then
          vim.v.fcs_choice = "ask"
        elseif previous.hash ~= current then
          vim.v.fcs_choice = "reload"
          vim.schedule(function()
            vim.notify("Reloaded from disk over unsaved edits: " .. name, vim.log.levels.WARN)
          end)
        end
      end
    end,
  })

  -- Check hidden buffers too. Leave insert mode, prompts, and terminal input uninterrupted.
  local active = assert(vim.uv.new_timer())
  timer = active
  active:start(
    3000,
    3000,
    vim.schedule_wrap(function()
      if timer ~= active or vim.api.nvim_get_mode().mode ~= "n" then
        return
      end
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if file_path(buf) then
          vim.cmd.checktime(tostring(buf))
        end
      end
    end)
  )
  vim.api.nvim_create_autocmd("VimLeavePre", { group = group, callback = stop_timer, once = true })
end

return M
