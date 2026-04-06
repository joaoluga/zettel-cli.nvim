--- Optional default keymaps.  Opt in with require('zettel-cli').setup({ keymaps = true }).

local M = {}

local defaults = {
	{ "<leader>zn", ":ZettelCliNew<CR>", "Zettel: new note" },
	{ "<leader>zl", ":ZettelCliLucky<CR>", "Zettel: open random note" },
	{ "<leader>zp", ":ZettelCliPreset<CR>", "Zettel: create from preset" },
	{ "<leader>zv", ":ZettelCliPreview<CR>", "Zettel: preview template" },
	{ "<leader>zf", ":ZettelCliFindNotes<CR>", "Zettel: find notes" },
	{ "<leader>zt", ":ZettelCliFindByTag<CR>", "Zettel: find by tag" },
	{ "<leader>zb", ":ZettelCliFindBacklinks<CR>", "Zettel: find backlinks" },
	{ "<leader>za", ":ZettelCliFindLinks<CR>", "Zettel: find links in file" },
}

function M.setup()
	for _, map in ipairs(defaults) do
		vim.keymap.set("n", map[1], map[2], { silent = true, desc = map[3] })
	end
end

return M
