-- PLAN metadata and calendar validation shared by the CLI and retire.
local M = {}
M.standard_keys = {id = true, done = true, context = true, commit = true, blocker = true, tags = true, ETC = true}
M.dimensions = {"impact", "exposure", "upfront", "carrying"}
for _, key in ipairs(M.dimensions) do M.standard_keys[key] = true end

local levels = {high = "10", medium = "5", low = "1"}
function M.rating(key, value)
	if not value then return nil end
	value = levels[value:lower()] or value
	if value == "1" or value == "5" or value == "10" then return value end
	if (key == "upfront" or key == "carrying") and value:match("^[1-9]$") then return value end
end

function M.rated(values)
	for _, key in ipairs(M.dimensions) do
		if not M.rating(key, values[key]) then return false end
	end
	return true
end

function M.key(key)
	return key:match("^[%a_][%w_-]*$") ~= nil
end

function M.put(metadata, key, value)
	if metadata.values[key] == nil then metadata.keys[#metadata.keys + 1] = key end
	metadata.values[key] = value
end

function M.empty()
	return { keys = {}, values = {} }
end

function M.parse(raw)
	local metadata = M.empty()
	if raw:sub(1, 1) ~= "(" or raw:sub(-1) ~= ")" then
		return nil, "expected metadata in parentheses"
	end
	local body = raw:sub(2, -2)
	local first = 1
	while first <= #body do
		local comma = body:find(", ", first, true)
		local pair = body:sub(first, comma and comma - 1 or #body)
		local key, value = pair:match("^([%a_][%w_-]*): (.+)$")
		if not key or value:match("^%s") or value:match("%s$") or value:find("%c") then
			return nil, "invalid metadata pair " .. pair
		end
		if metadata.values[key] then return nil, "duplicate metadata key " .. key end
		M.put(metadata, key, value)
		if not comma then return metadata end
		first = comma + 2
	end
	return nil, "empty metadata pair"
end

function M.split(text)
	-- Find a metadata-shaped suffix even when a metadata value contains balanced
	-- parentheses. Leave ordinary parentheses in the item text.
	local start = text:find(" %([%a_][%w_-]* *:")
	while start do
		local raw = text:sub(start + 1):gsub("[ \t]+$", "")
		local balanced = raw:match("^%b()$")
		if balanced then
			local metadata, err = M.parse(raw)
			return text:sub(1, start - 1), metadata, err, raw
		end
		start = text:find(" %([%a_][%w_-]* *:", start + 1)
	end
	return text, nil
end

-- Preserve an existing ID field even in a legacy or malformed suffix.
function M.existing_id(text, metadata)
	if metadata and metadata.values.id then return metadata.values.id end
	local suffix = text:match("(%b())[.!? \t]*$")
	if not suffix then return nil end
	local pairs = suffix:sub(2, -2):gsub("%b()", "")
	return pairs:match("^%s*id%s*:%s*([^,;%s]*)")
		or pairs:match("[,;]%s*id%s*:%s*([^,;%s]*)")
end

-- Display recognizes legacy semicolon separators and trailing punctuation
-- while parsing for writes still requires the current format.
function M.display_fields(text)
	local first, limit
	for start, after in text:gmatch("()%b()()") do
		if text:sub(after):match("^[.!?]*[ \t]*$") then first, limit = start + 1, after - 1 end
	end
	local fields = {}
	if not first then return fields end
	while first < limit do
		local key, separator, value_first = text:match("^([%a_][%w_-]*)(:? +)()", first)
		if not key or (separator:sub(1, 1) ~= ":" and key ~= "commit" and key ~= "done") then break end
		local value_last, next_field = limit - 1, limit
		local search = value_first
		while search < limit do
			local split, after, following, next_key, next_separator =
				text:find("[,;] +()([%a_][%w_-]*)(:? +)", search)
			if not split or split >= limit then break end
			if next_separator:sub(1, 1) == ":" or next_key == "commit" or next_key == "done" then
				value_last, next_field = split - 1, following
				break
			end
			search = after + 1
		end
		if M.standard_keys[key] and value_first <= value_last then
			fields[#fields + 1] = {key = key, first = first, key_last = first + #key - 1,
				value_first = value_first, value_last = value_last}
		end
		first = next_field
	end
	return fields
end

function M.format(text, metadata)
	local pairs = {}
	for _, key in ipairs(metadata.keys) do
		local value = metadata.values[key]
		if value ~= nil then pairs[#pairs + 1] = key .. ": " .. value end
	end
	if #pairs == 0 then return text end
	return text .. " (" .. table.concat(pairs, ", ") .. ")"
end

function M.id(value)
	return value and #value == 32 and value:match("^%x+$")
		and value:sub(13, 13) == "7" and value:sub(17, 17):lower():match("[89ab]")
end

function M.day(value)
	local year, month, day = value:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
	if not year then return end
	year, month, day = tonumber(year), tonumber(month), tonumber(day)
	local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
	local days = ({31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31})[month]
	if year > 0 and days and day >= 1 and day <= days then return year, month, day end
end

function M.ordinal(value)
	local year, month, day = M.day(value)
	if not year then return end
	local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
	local prior = year - 1
	return prior * 365 + math.floor(prior / 4) - math.floor(prior / 100)
		+ math.floor(prior / 400) + ({0,31,59,90,120,151,181,212,243,273,304,334})[month]
		+ (leap and month > 2 and 1 or 0) + day
end

function M.timestamp(value)
	local date, hour, minute, second, tail =
		value:match("^(%d%d%d%d%-%d%d%-%d%d)T(%d%d):(%d%d):(%d%d)(.*)$")
	if not date or not M.day(date) or tonumber(hour) > 23
		or tonumber(minute) > 59 or tonumber(second) > 60 then return false end
	tail = tail:gsub("^%.%d+", "")
	if tail == "Z" then return true end
	local offset_hour, offset_minute = tail:match("^[+-](%d%d):(%d%d)$")
	return offset_hour ~= nil and tonumber(offset_hour) <= 23 and tonumber(offset_minute) <= 59
end

function M.sort_key(value)
	if not value or not M.timestamp(value) then return nil end
	local date, h, m, s, tail = value:match("^(.+)T(%d%d):(%d%d):(%d%d)(.*)$")
	local fraction = tail:match("^%.(%d+)") or ""
	local sign, hours, minutes = tail:match("([+-])(%d%d):(%d%d)$")
	local offset = sign and (tonumber(hours) * 3600 + tonumber(minutes) * 60) or 0
	if sign == "-" then offset = -offset end
	return string.format("%012d", M.ordinal(date) * 86400 + h * 3600 + m * 60 + s - offset)
		.. (fraction .. "000000000"):sub(1, 9)
end

function M.tags(value, normalize)
	local keys, seen = {}, {}
	for tag in value:gmatch("%S+") do
		if normalize and tag:sub(1, 1) ~= "#" then tag = "#" .. tag end
		if not tag:match("^#[%w_%-\128-\255]+$") or seen[tag] then
			return nil, "invalid or duplicate tag " .. tag
		end
		keys[#keys + 1], seen[tag] = tag, true
	end
	if #keys == 0 or (not normalize and table.concat(keys, " ") ~= value) then
		return nil, "tags need space-separated hashtags"
	end
	return keys, seen
end

function M.issues(text, metadata, done, require_ratings)
	local issues = {}
	local function add(issue) issues[#issues + 1] = issue end
	if not text or not text:match("%S") then add("empty item text") end
	for group in (text or ""):gmatch("%b()") do
		if M.standard_keys[group:match("^%(([%a_]+): ")] then
			add("item metadata must be in one suffix at the end of the line")
			break
		end
	end
	local values = metadata and metadata.values or {}
	local present = 0
	for _, key in ipairs(M.dimensions) do
		local value = values[key]
		if value then
			present = present + 1
			if value ~= "?" and not M.rating(key, value) then
				local cost = key == "upfront" or key == "carrying"
				add(key .. (cost and " must be an integer from 1 to 10" or " must be 1, 5 or 10"))
			end
		end
	end
	if (present > 0 and present < #M.dimensions) or (require_ratings and not M.rated(values)) then
		add("supply all four ratings with --ratings IMPACT,EXPOSURE,UPFRONT,CARRYING")
	end
	if not values.id then add("missing id")
	elseif not M.id(values.id) then add("id must be a compact UUIDv7") end
	if done and not values.done then add("completed item is missing done")
	elseif values.done and not M.timestamp(values.done) then add("done must be an RFC3339 datetime")
	elseif not done and values.done then add("open item has a done datetime") end
	if values.tags then
		local tags, err = M.tags(values.tags)
		if not tags then add(err) end
	end
	if values.ETC and not (values.ETC:match("^%d+$") or values.ETC:match("^%d+%.%d+$")) then
		add("ETC must be a nonnegative number of agent-hours")
	end
	return issues
end

return M
