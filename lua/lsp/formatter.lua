local config = {}

local disabled_dirs_file = vim.fn.stdpath("config") .. "/format_disabled_dirs.txt"
local cached_mtime = nil
local cached_dirs = {}

local function normalize_path(path)
	local expanded = vim.fn.expand(path)
	local real = vim.uv.fs_realpath(expanded)
	local norm = vim.fs.normalize(real or expanded)
	if #norm > 1 and norm:sub(-1) == "/" then
		norm = norm:sub(1, -2)
	end
	return norm
end

local function load_disabled_dirs()
	local stat = vim.uv.fs_stat(disabled_dirs_file)
	if not stat then
		cached_mtime = nil
		cached_dirs = {}
		return cached_dirs
	end

	local mtime = stat.mtime.sec * 1e9 + (stat.mtime.nsec or 0)
	if cached_mtime == mtime then
		return cached_dirs
	end

	local dirs = {}
	local ok, lines = pcall(vim.fn.readfile, disabled_dirs_file)
	if ok then
		for _, line in ipairs(lines) do
			local trimmed = vim.trim(line)
			if trimmed ~= "" and not vim.startswith(trimmed, "#") then
				table.insert(dirs, normalize_path(trimmed))
			end
		end
	end

	cached_mtime = mtime
	cached_dirs = dirs
	return cached_dirs
end

--- 判断指定 buffer 是否在禁用了自动格式化的目录下（或通过变量禁用）
---@param bufnr? integer
---@return boolean
function config.is_format_disabled(bufnr)
	bufnr = bufnr or vim.api.nvim_get_current_buf()
	if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
		return true
	end

	local bufname = vim.api.nvim_buf_get_name(bufnr)
	if bufname == "" then
		return false
	end

	local filepath = normalize_path(bufname)
	for _, dir in ipairs(load_disabled_dirs()) do
		if dir == "/" or filepath == dir or vim.startswith(filepath, dir .. "/") then
			return true
		end
	end
	return false
end

function config.formatter()
	-- Utilities for creating configurations
	local util = require("formatter.util")

	-- Provides the Format, FormatWrite, FormatLock, and FormatWriteLock commands
	require("formatter").setup({
		-- Enable or disable logging
		logging = true,
		-- Set the log level
		log_level = vim.log.levels.WARN,
		-- All formatter configurations are opt-in
		filetype = {
			-- Formatter configurations for filetype "lua" go here
			-- and will be executed in order
			lua = {
				-- "formatter.filetypes.lua" defines default configurations for the
				-- "lua" filetype
				require("formatter.filetypes.lua").stylua,

				-- You can also define your own configuration
				function()
					-- Supports conditional formatting
					if util.get_current_buffer_file_name() == "special.lua" then
						return nil
					end

					-- Full specification of configurations is down below and in Vim help
					-- files
					return {
						exe = "stylua",
						args = {
							"--search-parent-directories",
							"--stdin-filepath",
							util.escape_path(util.get_current_buffer_file_path()),
							"--",
							"-",
						},
						stdin = true,
					}
				end,
			},

			-- Use the special "*" filetype for defining formatter configurations on
			-- any filetype
			python = {
				require("formatter.filetypes.python").black,

				-- You can also define your own configuration
				function()
					-- Supports conditional formatting
					if util.get_current_buffer_file_name() == "special.py" then
						return nil
					end

					-- Full specification of configurations is down below and in Vim help
					-- files
					return {
						exe = "black",
						args = {
							"-q",
							"-",
						},
						stdin = true,
					}
				end,
			},
			markdown = {
				function()
					if util.get_current_buffer_file_name() == "special.py" then
						return nil
					end
					return {
						exe = "prettier",
						args = {
							"--stdin-filepath",
							util.escape_path(util.get_current_buffer_file_path()),
							"--parser",
						},
						stdin = true,
					}
				end,
			},
			["*"] = {
				-- "formatter.filetypes.any" defines default configurations for any
				-- filetype
				require("formatter.filetypes.any").remove_trailing_whitespace,
			},
		},
	})

	-- 保存时自动格式化（跳过 format_disabled_dirs.txt 中的目录）
	vim.api.nvim_create_autocmd("BufWritePost", {
		group = vim.api.nvim_create_augroup("FormatAutogroup", { clear = true }),
		callback = function(args)
			if not config.is_format_disabled(args.buf) then
				vim.cmd("FormatWrite")
			end
		end,
	})

	-- 将指定目录（默认当前工作目录）加入 format_disabled_dirs.txt
	vim.api.nvim_create_user_command("FormatDisableDir", function(opts)
		local target = normalize_path(opts.args ~= "" and opts.args or vim.fn.getcwd())
		local lines = vim.uv.fs_stat(disabled_dirs_file) and vim.fn.readfile(disabled_dirs_file) or {}
		for _, line in ipairs(lines) do
			local trimmed = vim.trim(line)
			if trimmed ~= "" and not vim.startswith(trimmed, "#") and normalize_path(trimmed) == target then
				vim.notify("已在禁用格式化列表中: " .. target, vim.log.levels.INFO)
				return
			end
		end
		table.insert(lines, target)
		vim.fn.writefile(lines, disabled_dirs_file)
		cached_mtime = nil
		vim.notify("已禁用该目录自动格式化: " .. target, vim.log.levels.INFO)
	end, { nargs = "?", complete = "dir", desc = "Disable autoformat for a directory" })

	-- 将指定目录（默认当前工作目录）从 format_disabled_dirs.txt 移除
	vim.api.nvim_create_user_command("FormatEnableDir", function(opts)
		local target = normalize_path(opts.args ~= "" and opts.args or vim.fn.getcwd())
		if not vim.uv.fs_stat(disabled_dirs_file) then
			vim.notify("目录不在禁用列表中: " .. target, vim.log.levels.INFO)
			return
		end
		local lines = vim.fn.readfile(disabled_dirs_file)
		local kept, removed = {}, false
		for _, line in ipairs(lines) do
			local trimmed = vim.trim(line)
			if trimmed ~= "" and not vim.startswith(trimmed, "#") and normalize_path(trimmed) == target then
				removed = true
			else
				table.insert(kept, line)
			end
		end
		if removed then
			vim.fn.writefile(kept, disabled_dirs_file)
			cached_mtime = nil
			vim.notify("已恢复该目录自动格式化: " .. target, vim.log.levels.INFO)
		else
			vim.notify("目录不在禁用列表中: " .. target, vim.log.levels.INFO)
		end
	end, { nargs = "?", complete = "dir", desc = "Re-enable autoformat for a directory" })

	-- 快速打开编辑 format_disabled_dirs.txt
	vim.api.nvim_create_user_command("FormatDisabledDirs", function()
		vim.cmd.edit(vim.fn.fnameescape(disabled_dirs_file))
	end, { desc = "Edit format_disabled_dirs.txt" })
end

return config
