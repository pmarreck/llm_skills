local plan = require("plan_lib")
local meta = require("plan_meta")
local support = require("plans_support")
local M = {}

function M.decode(value)
	return (value:gsub("%%(%x%x)", function(byte) return string.char(tonumber(byte, 16)) end))
end

local function encode(value, safe)
	return (value:gsub(safe, function(byte) return string.format("%%%02X", byte:byte()) end))
end

function M.target(value, directory)
	if value:find("%c") then return nil, "control byte in link" end
	if value:match("^https?://[^/%s?#]+") then
		if value:find("%s") then return nil, "whitespace in URL" end
		return encode(value, "[\128-\255]")
	end
	if value:match("^[%w+.-]+:") or value:match("^[/~]") then
		return nil, "expected a relative path or an HTTP(S) URL"
	end
	local relative, fragment = value:match("^([^#]*)#?(.*)$")
	relative = M.decode(relative)
	if relative == "" or relative:find("%c") or relative:sub(1, 1) == "/" then
		return nil, "invalid relative path"
	end
	local absolute = plan.realpath(support.join(directory, relative), true)
	if not absolute then return nil, "path does not exist" end
	local uri = "file://" .. encode(absolute, "[^%w/_.~%-]")
	if fragment ~= "" then uri = uri .. "#" .. encode(M.decode(fragment), "[^%w_.~%-]") end
	return uri
end

local function visible(text)
	return (text:gsub("[%z\1-\8\11-\31\127]", "?"))
end

-- Match literal links in the prose as well as link-valued metadata. A
-- deliberate Markdown link or context value is validated even if missing.
function M.spans(text, fields)
	local spans = {}
	local function add(first, last, value, label, strict)
		for _, span in ipairs(spans) do
			if first <= span.last and last >= span.first then return end
		end
		spans[#spans + 1] = { first = first, last = last, value = value, label = label, strict = strict }
	end
	for first, label, dest, after in text:gmatch("()%[([^%]]+)%]%(([^)]+)%)()") do
		local path = dest:match("^<([^>]+)>") or dest:match("^%S+")
		if path and path:sub(1, 1) ~= "#" then add(first, after - 1, path, label, true) end
	end
	for _, field in ipairs(fields or meta.display_fields(text)) do
		if field.key == "context" then
			local first, last = field.value_first, field.value_last
			local value = text:sub(first, last)
			local inner = value:match("^`([^`]+)`$") or value:match("^<([^>]+)>$")
			if inner then first, last, value = first + 1, last - 1, inner end
			add(first, last, value, value, true)
		end
	end
	for first, uri in text:gmatch("()(https?://[^%s<>`%]%\"]+)") do
		uri = uri:gsub("[%.,;!]+$", "")
		while uri:sub(-1) == ")" do
			local _, opens = uri:gsub("%(", "")
			local _, closes = uri:gsub("%)", "")
			if closes <= opens then break end
			uri = uri:sub(1, -2)
		end
		add(first, first + #uri - 1, uri, uri, true)
	end
	for first, word, after in text:gmatch("()([%w_%.~%%/%-]+)()") do
		local path = word:gsub("%.$", "")
		local strict = path:match("/[^/]+%.%a[%w]*$") or path:match("^%.%./") or path:match("^%./")
		if path:sub(1, 1) ~= "/" and (strict or path:find("/", 1, true) or path:match("%.%a[%w]*$")) then
			local fragment = text:match("^#[%w_%%%-]+", after) or ""
			path = path .. fragment
			add(first, first + #path - 1, path, path, strict)
		end
	end
	table.sort(spans, function(a, b) return a.first < b.first end)
	return spans
end

function M.render(text, directory, terminal, color)
	if not terminal then return visible(text) end
	local fields = meta.display_fields(text)
	local spans = M.spans(text, fields)
	if color then
		for _, field in ipairs(fields) do
			spans[#spans + 1] = {first = field.first, last = field.key_last, key = field.key}
		end
		table.sort(spans, function(a, b) return a.first < b.first end)
	end
	local out, offset = {}, 1
	for _, span in ipairs(spans) do
		local uri = span.value and M.target(span.value, directory)
		if span.first >= offset and (uri or span.key) then
			out[#out + 1] = visible(text:sub(offset, span.first - 1))
			if span.key then
				out[#out + 1] = "\27[36m" .. span.key .. "\27[0m"
			else
				out[#out + 1] = "\27]8;;" .. uri .. "\27\\\27[4m" .. visible(span.label) .. "\27[24m\27]8;;\27\\"
			end
			offset = span.last + 1
		end
	end
	out[#out + 1] = visible(text:sub(offset))
	return table.concat(out)
end

return M
