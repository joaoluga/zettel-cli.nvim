--- Thin wrappers around vim.ui.* and buffer utilities used by commands.

local M = {}

--- Prompt the user for a note title via vim.ui.input.
-- @param callback fn(title: string)  Called only when a non-empty title is entered.
-- @param default  string|nil         Optional text to pre-fill the input field.
function M.prompt_title(callback, default)
	vim.ui.input({ prompt = "Note title: ", default = default }, function(input)
		if input and input ~= "" then
			callback(input)
		end
	end)
end

--- Show a sorted list of preset names via vim.ui.select.
-- @param presets  string[]           List of preset name strings.
-- @param callback fn(name: string)   Called with the chosen preset name.
function M.select_preset(presets, callback)
	local sorted = vim.deepcopy(presets)
	table.sort(sorted)
	vim.ui.select(sorted, {
		prompt = "Select preset:",
		format_item = function(item)
			return item
		end,
	}, function(choice)
		if choice then
			callback(choice)
		end
	end)
end

--- Open a new scratch buffer containing the given content.
-- The buffer is not associated with a file and is wiped on hide.
-- @param content   string    Text to place in the buffer (newlines split into lines).
-- @param filetype  string    Buffer filetype (e.g. 'markdown').
function M.open_scratch_buffer(content, filetype)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(content, "\n"))
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false
	if filetype then
		vim.bo[buf].filetype = filetype
	end
	vim.api.nvim_set_current_buf(buf)
end

return M
