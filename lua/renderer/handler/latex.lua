local Context = require('renderer.request.context')
local Indent = require('renderer.lib.indent')
local Marks = require('renderer.lib.marks')
local Node = require('renderer.lib.node')
local env = require('renderer.lib.env')
local iter = require('renderer.lib.iter')
local job = require('renderer.lib.job')
local log = require('renderer.core.log')
local str = require('renderer.lib.str')

---Draws latex formulas as the output of an external tool, which runs in the
---background. Until the output is ready, or when every tool fails, a formula
---is left as source
---@class renderer.handler.buf.Latex
---@field private context renderer.request.Context
---@field private marks renderer.Marks
---@field private config renderer.latex.Config
---@field private outputs table<string, string> formula -> converted text
local Handler = {}
Handler.__index = Handler

---@param buf integer
---@return renderer.handler.buf.Latex
function Handler.new(buf)
    local self = setmetatable({}, Handler)
    self.context = Context.get(buf)
    self.marks = Marks.new(self.context, true)
    self.config = self.context.config.latex
    self.outputs = {}
    return self
end

---@param root TSNode
---@param last boolean
---@return renderer.Mark[]
function Handler:run(root, last)
    if not self.config.enabled then
        return {}
    end

    local cmds = env.commands(self.config.converter)
    if #cmds == 0 then
        log.add('debug', 'ConverterNotFound', self.config.converter)
        return {}
    end

    local node = Node.new(self.context.buf, root)
    local count = str.char_count(node.text, '$')
    local include = (count <= 1 and self.config.inline)
        or (count >= 2 and self.config.block)
    if include then
        log.node('latex', node)
        self.context.latex:add(node)
    end

    if last then
        local nodes = {} ---@type renderer.Node[]
        for _, formula in ipairs(self.context.latex:get()) do
            local input = Handler.input(formula)
            local output = self:convert(cmds, input)
            if output then
                self.outputs[input] = output
                nodes[#nodes + 1] = formula
            end
        end
        local rows = self:rows(nodes)
        for row, row_nodes in pairs(rows) do
            self:render(row, row_nodes)
        end
    end

    return self.marks:get()
end

---@private
---@param node renderer.Node
---@return string
function Handler.input(node)
    local text = node.text
    return vim.trim(text:match('^%$*(.-)%$*$') or text)
end

---Output of the first converter that succeeds, each one runs only after the
---one before it failed. Nil while a converter runs or when all of them failed
---@private
---@param cmds string[]
---@param input string
---@return string?
function Handler:convert(cmds, input)
    local buf = self.context.buf
    for _, cmd in ipairs(cmds) do
        local result = job.run({ cmd = { cmd }, stdin = input }, function(out)
            -- half typed formulas fail on every edit, so this is not an error
            if not out.ok then
                log.add('debug', 'ConverterFailed', cmd, out.stderr)
            end
            job.refresh(buf)
        end)
        if not result then
            return nil
        elseif result.ok then
            return result.stdout
        end
    end
    return nil
end

---@private
---@param nodes renderer.Node[]
---@return table<integer, renderer.Node[]>
function Handler:rows(nodes)
    local position = self.config.position

    ---@param node renderer.Node
    ---@return integer, integer
    local function get(node)
        if position == 'below' and node:height() > 1 then
            return node.end_row, 0
        else
            return node.start_row, node.start_col
        end
    end

    table.sort(nodes, function(a, b)
        local a_row, a_col = get(a)
        local b_row, b_col = get(b)
        if a_row ~= b_row then
            return a_row < b_row
        else
            return a_col < b_col
        end
    end)

    local result = {} ---@type table<integer, renderer.Node[]>
    for _, node in ipairs(nodes) do
        local node_row = get(node)
        if not result[node_row] then
            result[node_row] = {}
        end
        local row = result[node_row]
        row[#row + 1] = node
    end
    return result
end

---@private
---@param row integer
---@param nodes renderer.Node[]
function Handler:render(row, nodes)
    local first = nodes[1]
    local indent = self:indent(first)

    local lines_above = {} ---@type string[]
    local lines_below = {} ---@type string[]
    local current = 0

    for _, node in ipairs(nodes) do
        local output = str.split(self.outputs[Handler.input(node)], '\n', true)
        if #output > 0 then
            -- add top and bottom padding around output
            for _ = 1, self.config.top_pad do
                table.insert(output, 1, '')
            end
            for _ = 1, self.config.bottom_pad do
                output[#output + 1] = ''
            end

            -- pad lines to the same width
            local width = vim.fn.max(iter.list.map(output, str.width))
            for i, line in ipairs(output) do
                output[i] = line .. str.pad(width - str.width(line))
            end

            -- center is only possible if formula is a single line
            local position = self.config.position
            if position == 'center' and node:height() > 1 then
                position = 'above'
            end

            -- absolute formula column
            local col ---@type integer
            if position == 'below' and node:height() > 1 then
                -- latex blocks include last line, unlike markdown blocks
                local _, line = node:line('below', 1)
                col = line and str.spaces('start', line) or 0
            else
                local _, line = node:line('first', 0)
                col = self.context:width({
                    text = line and line:sub(1, node.start_col) or '',
                    start_row = node.start_row,
                    start_col = 0,
                    end_row = node.start_row,
                    end_col = node.start_col,
                })
            end

            -- convert column to relative offset, include padding between formulas
            local prefix = math.max(col - current, current == 0 and 0 or 1)

            local above ---@type integer
            local below ---@type integer
            if position == 'above' then
                above = #output
                below = 0
            elseif position == 'below' then
                above = 0
                below = #output
            else
                assert(node:height() == 1, 'invalid center height')
                local center = math.floor(#output / 2) + 1
                above = center - 1
                below = #output - center
                self.marks:over(self.config, 'latex', node, {
                    virt_text = { { output[center], self.config.highlight } },
                    virt_text_pos = 'inline',
                    conceal = '',
                })
            end

            -- fill in new lines at top and bottom
            while #lines_above < above do
                table.insert(lines_above, 1, str.pad(current))
            end
            while #lines_below < below do
                lines_below[#lines_below + 1] = str.pad(current)
            end

            -- concatenate output onto lines
            for i, line in ipairs(lines_above) do
                local index = i - (#lines_above - above)
                local body = output[index] or str.pad(width)
                lines_above[i] = line .. str.pad(prefix) .. body
            end
            for i, line in ipairs(lines_below) do
                local index = i + (#output - below)
                local body = output[index] or str.pad(width)
                lines_below[i] = line .. str.pad(prefix) .. body
            end

            -- update current width of lines
            current = current + prefix + width
        end
    end

    ---@param lines string[]
    ---@param above boolean
    local function add_lines(lines, above)
        if #lines == 0 then
            return
        end
        self.marks:add(self.config, 'virtual_lines', row, 0, {
            virt_lines = iter.list.map(lines, function(line)
                return indent:copy():text(line, self.config.highlight):get()
            end),
            virt_lines_above = above,
        })
    end

    add_lines(lines_above, true)
    add_lines(lines_below, false)
end

---@private
---@param node renderer.Node
---@return renderer.Line
function Handler:indent(node)
    local buf = self.context.buf
    local markdown = vim.treesitter.get_node({
        bufnr = buf,
        pos = { node.start_row, node.start_col },
        lang = 'markdown',
    })
    if not markdown then
        return self.context.config:line()
    else
        return Indent.new(self.context, Node.new(buf, markdown)):line(true)
    end
end

---@class renderer.handler.Latex: renderer.Handler
local M = {}

---@param ctx renderer.handler.Context
---@return renderer.Mark[]
function M.parse(ctx)
    return Handler.new(ctx.buf):run(ctx.root, ctx.last)
end

return M
