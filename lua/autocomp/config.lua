local defaults = {
    enabled = true,
    completion = {
        autotrigger = true,
        extra_trigger_characters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_',
        completeopt = { 'menuone', 'noselect', 'popup', 'fuzzy' },
        pumborder = 'rounded',
    },
    snippets = true,
    fix_include_delimiters = true,
    keys = {
        next = '<Tab>',
        previous = '<S-Tab>',
        confirm = '<CR>',
        cancel = '<C-e>',
        cancel_or_end = '<C-ESC>',
        trigger = '<C-Space>',
        path = '<C-f>',
    },
    fallback = {},
}

local function fields(opts, schema, prefix)
    assert(type(opts) == 'table', prefix .. ' must be a table')
    for name in pairs(opts) do
        assert(schema[name] ~= nil, 'autocomp: unknown ' .. prefix .. '.' .. tostring(name))
    end
end

return function(opts)
    if opts == nil then opts = {} end
    fields(opts, defaults, 'setup')
    local cfg = vim.deepcopy(defaults)
    for name, value in pairs(opts) do
        if name == 'keys' and value == false then
            cfg.keys = {}
        elseif type(defaults[name]) == 'boolean' then
            vim.validate(name, value, 'boolean')
            cfg[name] = value
        else
            fields(value, name == 'fallback' and defaults.keys or defaults[name], name)
            for k, v in pairs(value) do cfg[name][k] = vim.deepcopy(v) end
        end
    end
    local c = cfg.completion
    vim.validate('autotrigger', c.autotrigger, 'boolean')
    vim.validate('extra_trigger_characters', c.extra_trigger_characters, 'string')
    if c.pumborder ~= false then vim.validate('pumborder', c.pumborder, 'string') end
    if c.completeopt ~= false then
        assert(type(c.completeopt) == 'table' and vim.islist(c.completeopt), 'completeopt must be a list')
        for _, v in ipairs(c.completeopt) do
            assert(type(v) == 'string' and v:match('^%a+$'), 'invalid completeopt entry')
        end
        c.completeopt = table.concat(c.completeopt, ',')
    end
    for name, v in pairs(cfg.fallback) do
        assert(name ~= 'trigger' and name ~= 'path', 'no fallback for ' .. name)
        vim.validate('fallback.' .. name, v, { 'string', 'function' })
    end
    local used = {}
    for name, key in pairs(cfg.keys) do
        if key ~= false then
            assert(type(key) == 'string' and key ~= '', 'invalid key for ' .. name)
            local code = vim.keycode(key)
            -- Neovim's MAXMAPLEN counts the expanded lhs in bytes.
            assert(#code > 0 and #code <= 50 and not key:find('\0', 1, true), 'invalid key for ' .. name)
            if used[code] then
                error(('autocomp: %s and %s both bind %s'):format(used[code], name, key))
            end
            used[code] = name
        end
    end
    return cfg
end
