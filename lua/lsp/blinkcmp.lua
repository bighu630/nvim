local function config()
	return {
		keymap = {
			-- set to 'none' to disable the 'default' preset
			preset = "default",

			["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
			["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
			["<CR>"] = {
				"accept",
				"fallback",
			},
			["<Up>"] = { "select_prev", "fallback" },
			["<Down>"] = { "select_next", "fallback" },

			-- disable a keymap from the preset
			["<C-e>"] = false,

			-- show with a list of providers
			["<C-space>"] = {
				function(cmp)
					return cmp.show({ providers = { "snippets" } })
				end,
			},
		},
		fuzzy = {
			-- v2 (main) 暂无预编译二进制且本机未安装 Rust，先使用纯 Lua 实现
			-- 后续安装 Rust 或官方发布 v2 正式 tag 后，可切换为 "prefer_rust_with_warning"
			implementation = "lua",
		},
		sources = {
			default = { "lsp", "path", "snippets", "buffer" },
			providers = {
				lsp = {
					name = "LSP",
					module = "blink.cmp.sources.lsp",
				},
				path = {
					name = "Path",
					module = "blink.cmp.sources.path",
					score_offset = 3,
					opts = {
						trailing_slash = false,
						label_trailing_slash = true,
						get_cwd = function(context)
							return vim.fn.expand(("#%d:p:h"):format(context.bufnr))
						end,
						show_hidden_files_by_default = false,
					},
				},
				snippets = {
					name = "Snippets",
					module = "blink.cmp.sources.snippets",
					score_offset = -3,
					opts = {
						friendly_snippets = true,
						-- search_paths = { vim.fn.stdpath("config") .. "/my-snippets" },
						global_snippets = { "all" },
						extended_filetypes = {},
					},
				},
				buffer = {
					name = "Buffer",
					module = "blink.cmp.sources.buffer",
					-- fallback = "lsp",
				},
			},
		},
		completion = {
			accept = { auto_brackets = { enabled = true } },
			documentation = {
				auto_show = true,
				auto_show_delay_ms = 500,
				window = { border = "single" },
			},
			ghost_text = {
				enabled = false,
			},
			menu = {
				border = "rounded",
				draw = {
					columns = { { "label", "label_description", gap = 1 }, { "kind_icon", "kind", gap = 1 } },
				},
			},
		},
		signature = { window = { border = "single" } },
		enabled = function()
			return not vim.tbl_contains({ "NvimTree", "AvanteInput", "DressingInput" }, vim.bo.filetype)
				and vim.bo.buftype ~= "prompt"
		end,
	}
end

return {
	"saghen/blink.cmp",
	branch = "main", -- v2 目前在 main 分支开发（官方发布 v2.* tag 后可改为 version = "2.*"）
	dependencies = {
		"saghen/blink.lib",
		-- optional: provides snippets for the snippet source
		"rafamadriz/friendly-snippets",
	},
	-- 若后续安装 Rust 启用原生 fuzzy matcher，可取消注释：
	-- build = function()
	-- 	require("blink.cmp").build():pwait()
	-- end,
	event = "BufReadPre",
	-- https://github.com/chrisgrieser/.config/blob/main/nvim/lua/plugins/blink-cmp.lua

	---@module "blink.cmp"
	---@type blink.cmp.Config
	opts = config(),
	opts_extend = { "sources.default" },
}
