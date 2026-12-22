---@module 'luassert'

local job = require('renderer.lib.job')
local util = require('tests.util')

---Lets the job callbacks and the update they schedule run
local function settle()
    for _ = 1, 10 do
        vim.wait(10)
    end
end

---@param lines string[]
---@param opts? renderer.UserConfig
local function setup(lines, opts)
    util.setup.text(lines, opts)
    settle()
end

describe('latex', function()
    local m22 = {
        input = '\\begin{pmatrix}1 & 2\\\\3 & 4\\end{pmatrix}',
        output = { '⎛1  2⎞', '⎝3  4⎠' },
    }

    local m33 = {
        input = '\\begin{pmatrix}1 & 2 & 3\\\\4 & 5 & 6\\\\7 & 8 & 9\\end{pmatrix}',
        output = { '⎛1  2  3⎞', '⎜4  5  6⎟', '⎝7  8  9⎠' },
    }

    local lines = {
        '',
        '$' .. m22.input .. '$',
        '',
        '$' .. m22.input .. '$ & $' .. m33.input .. '$',
        '',
        '$' .. m22.input .. '$ & $$',
        m33.input,
        '$$ & $' .. m22.input .. '$',
    }

    before_each(function()
        job.reset()
        util.system.mock('utftex', {
            [m22.input] = m22.output,
            [m33.input] = m33.output,
            ['\\frac{1}{'] = false,
        })
    end)

    after_each(function()
        util.system.revert()
    end)

    it('default', function()
        setup(lines, {
            latex = { converter = 'utftex' },
        })
        util.assert_screen({
            '',
            '⎛1  2⎞',
            '⎝3  4⎠',
            '',
            '⎛1  2⎞   ⎛1  2  3⎞',
            '⎝3  4⎠ & ⎜4  5  6⎟',
            '         ⎝7  8  9⎠',
            '',
            '         ⎛1  2  3⎞',
            '         ⎜4  5  6⎟',
            '⎛1  2⎞   ⎝7  8  9⎠',
            '⎝3  4⎠ & $$',
            '\\begin{pmatrix}1 & 2 & 3\\4 & 5 & 6\\7 & 8 & 9\\end{pmatrix}',
            '     ⎛1  2⎞',
            '$$ & ⎝3  4⎠',
        })
    end)

    it('above', function()
        setup(lines, {
            latex = { converter = 'utftex', position = 'above' },
        })
        util.assert_screen({
            '',
            '⎛1  2⎞',
            '⎝3  4⎠',
            '$\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$',
            '',
            '                                            ⎛1  2  3⎞',
            '⎛1  2⎞                                      ⎜4  5  6⎟',
            '⎝3  4⎠                                      ⎝7  8  9⎠',
            '$\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$ & $\\begin{pmatrix}1 & 2 & 3\\4 & 5 & 6\\',
            '',
            '                                            ⎛1  2  3⎞',
            '⎛1  2⎞                                      ⎜4  5  6⎟',
            '⎝3  4⎠                                      ⎝7  8  9⎠',
            '$\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$ & $$',
            '\\begin{pmatrix}1 & 2 & 3\\4 & 5 & 6\\7 & 8 & 9\\end{pmatrix}',
            '     ⎛1  2⎞',
            '     ⎝3  4⎠',
            '$$ & $\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$',
        })
    end)

    it('below', function()
        setup(lines, {
            latex = { converter = 'utftex', position = 'below' },
        })
        util.assert_screen({
            '',
            '$\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$',
            '⎛1  2⎞',
            '⎝3  4⎠',
            '',
            '$\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$ & $\\begin{pmatrix}1 & 2 & 3\\4 & 5 & 6\\',
            '⎛1  2⎞                                      ⎛1  2  3⎞',
            '⎝3  4⎠                                      ⎜4  5  6⎟',
            '                                            ⎝7  8  9⎠',
            '',
            '$\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$ & $$',
            '⎛1  2⎞',
            '⎝3  4⎠',
            '\\begin{pmatrix}1 & 2 & 3\\4 & 5 & 6\\7 & 8 & 9\\end{pmatrix}',
            '$$ & $\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$',
            '⎛1  2  3⎞ ⎛1  2⎞',
            '⎜4  5  6⎟ ⎝3  4⎠',
            '⎝7  8  9⎠',
        })
    end)

    it('padded', function()
        setup(lines, {
            latex = { converter = 'utftex', top_pad = 1, bottom_pad = 1 },
        })
        util.assert_screen({
            '',
            '',
            '⎛1  2⎞',
            '⎝3  4⎠',
            '',
            '',
            '',
            '⎛1  2⎞   ⎛1  2  3⎞',
            '⎝3  4⎠ & ⎜4  5  6⎟',
            '         ⎝7  8  9⎠',
            '',
            '',
            '',
            '         ⎛1  2  3⎞',
            '         ⎜4  5  6⎟',
            '         ⎝7  8  9⎠',
            '⎛1  2⎞',
            '⎝3  4⎠ & $$',
            '',
            '\\begin{pmatrix}1 & 2 & 3\\4 & 5 & 6\\7 & 8 & 9\\end{pmatrix}',
            '',
            '     ⎛1  2⎞',
            '$$ & ⎝3  4⎠',
            '',
        })
    end)

    it('waits for the converter', function()
        local formula = { '', '$' .. m22.input .. '$' }
        util.system.mock('utftex', { [m22.input] = m22.output }, {
            hold = true,
        })
        setup(formula, { latex = { converter = 'utftex' } })
        util.assert_screen({
            '',
            '$\\begin{pmatrix}1 & 2\\3 & 4\\end{pmatrix}$',
        })
        util.system.release()
        settle()
        util.assert_screen({ '', '⎛1  2⎞', '⎝3  4⎠' })
    end)

    it('converter fails', function()
        local formula = { '$\\frac{1}{$' }
        setup(formula, { latex = { converter = 'utftex' } })
        local buf, win =
            vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
        require('renderer.core.ui').update(buf, win, 'Test', true)
        settle()
        util.assert_screen(formula)
        assert.same(1, #vim.system.calls)
    end)
end)
