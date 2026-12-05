local meta = require("plan_meta")
local M = {}

local unix_epoch = meta.ordinal("1970-01-01")
local zones = {UTC = 0, GMT = 0, EST = -300, EDT = -240}
local deadline_words = {due = true, deadline = true, by = true, ["until"] = true}

local function read_clock(tail)
	local hour, minute, next_byte = tail:match("^[T ](%d%d?):(%d%d)()")
	if not hour then
		return {hour = 0, min = 0, sec = 0, fraction = ""}, 1
	end
	local second, after_second = tail:match("^:(%d%d)()", next_byte)
	local fraction, after_fraction = tail:match("^%.(%d+)()", after_second or next_byte)
	next_byte = after_fraction or after_second or next_byte
	hour, minute, second = tonumber(hour), tonumber(minute), tonumber(second or "0")
	if hour > 23 or minute > 59 or second > 59 then return nil end
	if tail:sub(next_byte, next_byte) == ":" then return nil end

	local offset
	local sign, offset_hours, offset_minutes, after_offset =
		tail:match("^([+-])(%d%d):(%d%d)()", next_byte)
	if after_offset then
		offset_hours, offset_minutes = tonumber(offset_hours), tonumber(offset_minutes)
		if offset_hours > 23 or offset_minutes > 59 then return nil end
		offset = (offset_hours * 60 + offset_minutes) * (sign == "-" and -1 or 1)
		next_byte = after_offset
	elseif tail:sub(next_byte, next_byte) == "Z" then
		offset, next_byte = 0, next_byte + 1
	else
		local zone, after_zone = tail:match("^ +(%u+)%f[^%a]()", next_byte)
		if zone and #zone >= 2 and #zone <= 5 then
			offset = zones[zone]
			if offset == nil then return nil end
			next_byte = after_zone
		end
	end
	return {hour = hour, min = minute, sec = second, fraction = ((fraction or "") .. "000000000"):sub(1, 9),
		offset = offset, timed = true}, next_byte
end

local function date_at(text, first, after, year, month, day)
	if first > 1 and text:sub(first - 1, first - 1):match("[%w_./%%-]") then return end
	local calendar = ("%04d-%02d-%02d"):format(year, month, day)
	if calendar < "1970-01-01" or calendar > "2262-04-11" or not meta.day(calendar) then return end

	local clock, next_byte = read_clock(text:sub(after))
	if not clock then return end
	local last = after + next_byte - 2
	local remainder = text:sub(last + 1)
	if remainder:match("^[%w_/%-]") or remainder:match("^%.[%w_]") then return end
	clock.day, clock.month, clock.year = day, month, year
	clock.calendar, clock.first, clock.source = calendar, first, text:sub(first, last)
	return clock
end

local function is_deadline(text, first)
	local prefix = text:sub(1, first - 1):lower():gsub("[%s:(=]+$", "")
	local previous = prefix:match("(%a+)$")
	if previous == "on" or previous == "for" then previous = prefix:match("(%a+)%s+%a+$") end
	return deadline_words[previous] == true
end

local function each_date(text, visit)
	for first, year, month, day, after in text:gmatch("()(%d%d%d%d)%-(%d%d)%-(%d%d)()") do
		local date = date_at(text, first, after, tonumber(year), tonumber(month), tonumber(day))
		if date then visit(date) end
	end
	for first, year, month, day, after in text:gmatch("()(%d%d%d%d)/(%d%d?)/(%d%d?)()") do
		local date = date_at(text, first, after, tonumber(year), tonumber(month), tonumber(day))
		if date then visit(date) end
	end
	for first, month, day, year, after in text:gmatch("()(%d%d?)/(%d%d?)/(%d+)()") do
		if #year == 2 or #year == 4 then
			local number = tonumber(year)
			if #year == 2 then number = number + (number < 70 and 2000 or 1900) end
			local date = date_at(text, first, after, number, tonumber(month), tonumber(day))
			if date then visit(date) end
		end
	end
end

local function seconds_since_epoch(date, local_epoch)
	if date.offset == nil then
		return local_epoch({year = date.year, month = date.month, day = date.day,
			hour = date.hour, min = date.min, sec = date.sec})
	end
	return (meta.ordinal(date.calendar) - unix_epoch) * 86400
		+ date.hour * 3600 + date.min * 60 + date.sec - date.offset * 60
end

local function as_ns(date, now, local_epoch)
	local seconds = seconds_since_epoch(date, local_epoch)
	if not seconds or seconds < 0 or seconds > now then return end
	local ns = ("%.0f"):format(seconds) .. (date.fraction .. "000000000"):sub(1, 9)
	ns = ns:gsub("^0+", "")
	if ns == "" then ns = "0" end
	if #ns > 19 or (#ns == 19 and ns > "9223372036854775807") then return end
	return {ns = ns, source = date.source}
end

local function starts_with_date(text, visit)
	each_date(text, function(date)
		if date.first == 1 then visit(date) end
	end)
end

function M.epoch_second(timestamp, local_epoch)
	local seconds
	starts_with_date(timestamp, function(date) seconds = seconds_since_epoch(date, local_epoch) end)
	return seconds
end

function M.for_item(text, done, done_field, now, local_epoch)
	local selected, ambiguous
	local function consider(date)
		if not selected then selected = date; return end
		if date.calendar ~= selected.calendar then ambiguous = true; return end
		if date.timed and selected.timed and
			(date.hour ~= selected.hour or date.min ~= selected.min or date.sec ~= selected.sec
				or date.offset ~= selected.offset or date.fraction ~= selected.fraction) then
			ambiguous = true
		elseif (date.timed and not selected.timed)
			or (date.timed == selected.timed and date.first < selected.first) then
			selected = date
		end
	end

	if done then
		if done_field then
			starts_with_date(done_field, consider)
		else
			local lower = text:lower()
			for _, marker in ipairs({"done", "completed", "finished"}) do
				for first in lower:gmatch("[%(,;]%s*" .. marker .. "%s*:?%s+()") do
					starts_with_date(text:sub(first):match("^[^,;%)]+") or "", consider)
				end
				for first in lower:gmatch("%f[%a]" .. marker .. "%s+on%s+()") do
					starts_with_date(text:sub(first), consider)
				end
			end
		end
	else
		local prose = text:gsub("`[^`]*`", " "):gsub("(%b[])%b()", "%1"):gsub("https?://%S+", " ")
		each_date(prose, function(date)
			if not is_deadline(prose, date.first) then consider(date) end
		end)
	end
	if selected and not ambiguous then return as_ns(selected, now, local_epoch) end
end

return M
