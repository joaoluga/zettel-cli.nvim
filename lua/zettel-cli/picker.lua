--- Finder commands: find_notes, find_by_tag, find_backlinks, find_links.
-- Data is gathered by delegating to `zettel-cli search`; this module is
-- responsible only for picker layout, entry formatting, keymaps, and preview.
--
-- Backend selection uses a dispatch table: each backend (snacks / telescope /
-- builtin) is a self-contained table of functions keyed by command name.
-- The public API resolves the active backend once per call and delegates
-- directly — no if/elseif chains.

local M = {}

local config = require("zettel-cli.config")
local runner = require("zettel-cli.runner")

-- ─── Backend detection ───────────────────────────────────────────────────────

local function has(mod)
	return package.loaded[mod] ~= nil or (pcall(require, mod))
end

local function active_backend()
	if has("snacks")    then return "snacks"    end
	if has("telescope") then return "telescope" end
	return "builtin"
end

-- ─── Shared helpers ──────────────────────────────────────────────────────────

local function insert_wikilink(buf, win, stem)
	local link = "[[" .. stem .. "]]"
	local row, col = unpack(vim.api.nvim_win_get_cursor(win))
	local line = vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1] or ""
	vim.api.nvim_buf_set_lines(buf, row - 1, row, false, {
		line:sub(1, col) .. link .. line:sub(col + 1),
	})
	vim.api.nvim_win_set_cursor(win, { row, col + #link })
end

local function current_path()
	local p = vim.api.nvim_buf_get_name(0)
	return p ~= "" and p or nil
end

local function current_stem()
	local p = current_path()
	return p and vim.fn.fnamemodify(p, ":t:r") or nil
end

--- Build a tag → list-of-files map from `zettel-cli search --by-tag` output.
-- Plain output format: `#tag\t/full/path/to/file.md` (one record per line).
-- Both inline #hashtags and frontmatter `tags:` entries are normalised to the
-- `#tag` form by the CLI.  Lines that do not start with `#` are ignored.
-- Files are deduplicated per tag so a note that carries a tag from both
-- sources never appears twice under the same tag.
local function build_tag_map(root)
	local tag_map = {}
	local seen    = {}  -- seen[tag][file] = true

	for _, line in ipairs(runner.search({ "--by-tag", "--path", root })) do
		local tag, file = line:match("^#([^\t]+)\t(.+)$")
		if tag and file then
			if not tag_map[tag] then
				tag_map[tag] = {}
				seen[tag]    = {}
			end
			if not seen[tag][file] then
				seen[tag][file] = true
				table.insert(tag_map[tag], file)
			end
		end
	end

	return tag_map
end

-- ─── Per-backend file-list helpers ───────────────────────────────────────────
-- Shared primitives used by the backend tables below.

local function snacks_open_files(title, files)
	local items = vim.tbl_map(function(f)
		return { text = vim.fn.fnamemodify(f, ":t"), file = f }
	end, files)

	require("snacks").picker.pick({
		title   = title,
		items   = items,
		format  = "file",
		confirm = function(picker, item)
			picker:close()
			if item and item.file then
				vim.cmd("edit " .. vim.fn.fnameescape(item.file))
			end
		end,
	})
end

local function telescope_open_files(title, files, origin_buf, origin_win)
	local pickers      = require("telescope.pickers")
	local finders      = require("telescope.finders")
	local conf         = require("telescope.config").values
	local actions      = require("telescope.actions")
	local action_state = require("telescope.actions.state")

	pickers.new({}, {
		prompt_title = title,
		finder = finders.new_table({
			results     = files,
			entry_maker = function(file)
				return { value = file, display = vim.fn.fnamemodify(file, ":t"), ordinal = file, path = file }
			end,
		}),
		sorter    = conf.generic_sorter({}),
		previewer = conf.file_previewer({}),
		attach_mappings = function(pb, map)
			actions.select_default:replace(function()
				local entry = action_state.get_selected_entry()
				actions.close(pb)
				if entry then vim.cmd("edit " .. vim.fn.fnameescape(entry.value)) end
			end)
			map({ "i", "n" }, "<C-i>", function()
				local entry = action_state.get_selected_entry()
				actions.close(pb)
				if entry then
					insert_wikilink(origin_buf, origin_win, vim.fn.fnamemodify(entry.value, ":t:r"))
				end
			end)
			return true
		end,
	}):find()
end

local function builtin_open_files(prompt, files)
	vim.ui.select(files, {
		prompt      = prompt,
		format_item = function(f) return vim.fn.fnamemodify(f, ":t") end,
	}, function(choice)
		if choice then vim.cmd("edit " .. vim.fn.fnameescape(choice)) end
	end)
end

-- ─── Backend dispatch tables ─────────────────────────────────────────────────
-- Each table implements the same four commands for its picker library.
-- The public API selects the right table via active_backend() and calls
-- the method directly — no if/elseif branching at the call site.

local backends = {}

-- ── snacks.nvim ──────────────────────────────────────────────────────────────

backends.snacks = {
	find_notes = function(root, _, _)
		require("snacks").picker.files({ cwd = root, title = "Zettel Notes" })
	end,

	find_by_tag = function(root, origin_buf, origin_win)
		local tag_map = build_tag_map(root)
		local tags    = vim.tbl_keys(tag_map)
		if #tags == 0 then
			vim.notify("[zettel-cli] no tags found under " .. root, vim.log.levels.INFO)
			return
		end
		table.sort(tags)

		vim.ui.select(tags, {
			prompt      = "Tag:",
			format_item = function(t) return t .. " (" .. #tag_map[t] .. ")" end,
		}, function(tag)
			if not tag then return end
			snacks_open_files("Notes tagged #" .. tag, tag_map[tag])
		end)
	end,

	find_backlinks = function(root, stem, origin_buf, origin_win)
		local files = runner.search({ "--by-backlink", stem, "--path", root })
		if #files == 0 then
			vim.notify("[zettel-cli] no backlinks found for [[" .. stem .. "]]", vim.log.levels.INFO)
			return
		end
		snacks_open_files("Backlinks → " .. stem, files)
	end,

	find_links = function(root, path, origin_buf, origin_win)
		local files = runner.search({ "--by-link", path, "--path", root })
		if #files == 0 then
			vim.notify("[zettel-cli] no outgoing links in current note", vim.log.levels.INFO)
			return
		end
		snacks_open_files("Outgoing Links", files)
	end,
}

-- ── telescope.nvim ───────────────────────────────────────────────────────────

backends.telescope = {
	find_notes = function(root, _, _)
		require("telescope.builtin").find_files({ search_dirs = { root }, prompt_title = "Zettel Notes" })
	end,

	find_by_tag = function(root, origin_buf, origin_win)
		local pickers      = require("telescope.pickers")
		local finders      = require("telescope.finders")
		local conf         = require("telescope.config").values
		local actions      = require("telescope.actions")
		local action_state = require("telescope.actions.state")

		local tag_map = build_tag_map(root)
		local tags    = vim.tbl_keys(tag_map)
		if #tags == 0 then
			vim.notify("[zettel-cli] no tags found under " .. root, vim.log.levels.INFO)
			return
		end
		table.sort(tags)

		pickers.new({}, {
			prompt_title = "Zettel Tags",
			finder       = finders.new_table({ results = tags }),
			sorter       = conf.generic_sorter({}),
			attach_mappings = function(pb1)
				actions.select_default:replace(function()
					local tag = action_state.get_selected_entry()[1]
					actions.close(pb1)
					if tag then
						telescope_open_files("#" .. tag, tag_map[tag], origin_buf, origin_win)
					end
				end)
				return true
			end,
		}):find()
	end,

	find_backlinks = function(root, stem, origin_buf, origin_win)
		local files = runner.search({ "--by-backlink", stem, "--path", root })
		if #files == 0 then
			vim.notify("[zettel-cli] no backlinks found for [[" .. stem .. "]]", vim.log.levels.INFO)
			return
		end
		telescope_open_files("Backlinks → " .. stem, files, origin_buf, origin_win)
	end,

	find_links = function(root, path, origin_buf, origin_win)
		local files = runner.search({ "--by-link", path, "--path", root })
		if #files == 0 then
			vim.notify("[zettel-cli] no outgoing links in current note", vim.log.levels.INFO)
			return
		end
		telescope_open_files("Outgoing Links", files, origin_buf, origin_win)
	end,
}

-- ── vim.ui.select fallback ───────────────────────────────────────────────────

backends.builtin = {
	find_notes = function(root, _, _)
		builtin_open_files("Zettel Notes:", runner.search({ "--by-filename", "--path", root }))
	end,

	find_by_tag = function(root, origin_buf, origin_win)
		local tag_map = build_tag_map(root)
		local tags    = vim.tbl_keys(tag_map)
		if #tags == 0 then
			vim.notify("[zettel-cli] no tags found under " .. root, vim.log.levels.INFO)
			return
		end
		table.sort(tags)

		vim.ui.select(tags, {
			prompt      = "Tag:",
			format_item = function(t) return t .. " (" .. #tag_map[t] .. ")" end,
		}, function(tag)
			if not tag then return end
			builtin_open_files("#" .. tag .. ":", tag_map[tag])
		end)
	end,

	find_backlinks = function(root, stem, origin_buf, origin_win)
		local files = runner.search({ "--by-backlink", stem, "--path", root })
		if #files == 0 then
			vim.notify("[zettel-cli] no backlinks found for [[" .. stem .. "]]", vim.log.levels.INFO)
			return
		end
		builtin_open_files("Backlinks → " .. stem .. ":", files)
	end,

	find_links = function(root, path, origin_buf, origin_win)
		local files = runner.search({ "--by-link", path, "--path", root })
		if #files == 0 then
			vim.notify("[zettel-cli] no outgoing links in current note", vim.log.levels.INFO)
			return
		end
		builtin_open_files("Outgoing Links:", files)
	end,
}

-- ─── Public API ──────────────────────────────────────────────────────────────
-- Each function resolves context, then delegates to the active backend.
-- No branching here: backends[active_backend()] is the factory call.

function M.find_notes()
	local root = config.notes_path()
	backends[active_backend()].find_notes(root)
end

function M.find_by_tag()
	local root       = config.notes_path()
	local origin_buf = vim.api.nvim_get_current_buf()
	local origin_win = vim.api.nvim_get_current_win()
	backends[active_backend()].find_by_tag(root, origin_buf, origin_win)
end

function M.find_links()
	local path = current_path()
	if not path then
		vim.notify("[zettel-cli] current buffer has no file path", vim.log.levels.WARN)
		return
	end
	local root       = config.notes_path()
	local origin_buf = vim.api.nvim_get_current_buf()
	local origin_win = vim.api.nvim_get_current_win()
	backends[active_backend()].find_links(root, path, origin_buf, origin_win)
end

function M.find_backlinks()
	local stem = current_stem()
	if not stem then
		vim.notify("[zettel-cli] current buffer has no file path", vim.log.levels.WARN)
		return
	end
	local root       = config.notes_path()
	local origin_buf = vim.api.nvim_get_current_buf()
	local origin_win = vim.api.nvim_get_current_win()
	backends[active_backend()].find_backlinks(root, stem, origin_buf, origin_win)
end

return M
