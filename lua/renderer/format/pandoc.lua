---Documents that pandoc reads share one definition and differ only in their
---extension, so each gets its own format named after it. A file is converted
---to markdown in a read only buffer, which is then rendered by the markdown
---format. The root is the name of the format, never the language of a buffer,
---so that `file_types` and health can find it
---@param name string file extension, also the key under `convert`
---@param zip boolean the zip plugin opens these files as archives
---@return renderer.Format
local function build(name, zip)
    local pattern = '*.' .. name
    ---@type renderer.Format
    return {
        name = name,
        root = name,
        languages = {
            markdown = true,
            markdown_inline = true,
            html = false,
            latex = false,
        },
        handlers = {},
        source = {
            patterns = { pattern },
            config = name,
            takeover = zip and function()
                -- its group is nvim.zip from neovim 0.13 and zip before that
                for _, group in ipairs({ 'nvim.zip', 'zip' }) do
                    pcall(vim.api.nvim_clear_autocmds, {
                        group = group,
                        event = 'BufReadCmd',
                        pattern = pattern,
                    })
                end
            end or nil,
        },
    }
end

---@type renderer.Format[]
return {
    build('docx', true),
    build('odt', true),
    build('epub', true),
    build('rtf', false),
    build('ipynb', false),
}
