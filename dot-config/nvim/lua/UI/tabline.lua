--- Tabline label. Width is measured with strdisplaywidth so wide characters are
--- not split by the cut, and tabs get no per-kind colour: the selected tab uses
--- one chip, the rest share TabLineNotSel.
---@param MinimalLength number|nil minimum label width, empty or 0 disables it
---@param MaximumLength number|nil maximum label width, empty or 0 disables it
function MyTabLine_width_flexible(MinimalLength, MaximumLength)
    local s = ""
    local sep = "%#TabLineSelBorder# " -- 탭 구분자

    for i = 1, vim.fn.tabpagenr("$") do
        local tabname = vim.fn.gettabvar(i, "tabname", "Tab " .. i)

        -- userdata를 문자열로 변환
        if type(tabname) ~= "string" then tabname = (tostring(tabname) or "Tab ") .. i end

        -- Convert empty string or nil to nil
        if MinimalLength == "" or MinimalLength == 0 then MinimalLength = nil end
        if MaximumLength == "" or MaximumLength == 0 then MaximumLength = nil end

        -- 최대 길이 제한 (표시 폭 기준, 멀티바이트 문자는 쪼개지 않음)
        if MaximumLength and vim.fn.strdisplaywidth(tabname) > MaximumLength then
            local limit = MaximumLength - 3
            local chars = vim.fn.strchars(tabname)
            local cut = vim.fn.strcharpart(tabname, 0, chars)
            while chars > 0 and vim.fn.strdisplaywidth(cut) > limit do
                chars = chars - 1
                cut = vim.fn.strcharpart(tabname, 0, chars)
            end
            tabname = cut .. "..."
        end

        -- 최소 길이 패딩 (표시 폭 기준)
        local name_width = vim.fn.strdisplaywidth(tabname)
        if MinimalLength and name_width < MinimalLength then
            local padding = math.max(0, MinimalLength - name_width - 4) -- 기본 패딩 제외
            local left_pad = math.floor(padding / 2)
            tabname = string.rep(" ", left_pad) .. tabname .. string.rep(" ", padding - left_pad)
        end

        -- 기본 좌우 패딩
        tabname = "  " .. tabname .. "  "

        local tab_format = "%" .. i .. "T" .. " " .. tabname .. " " -- 기본 포맷

        if i == vim.fn.tabpagenr() then
            s = s .. "%#TabLineSelBg#" .. tab_format .. "%#TabLineSelBorder#"
        else
            s = s .. "%#TabLineNotSel#" .. tab_format
        end

        if i < vim.fn.tabpagenr("$") + 1 then s = s .. sep end
    end

    s = s .. "%#TabLineFill#" .. "%="

    return s
end

-- tabline 설정
vim.o.tabline = "%!v:lua.MyTabLine_width_flexible(15, 45)"
