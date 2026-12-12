local ffi = require("ffi")
local plan = require("plan_lib")
local meta = require("plan_meta")
local dates = require("plan_dates")
local support = require("plans_support")

ffi.cdef [=[
int open(const char *path, int flags, ...);
int flock(int fd, int operation);
]=]

local M = {}

local function parse_meta(raw)
	if raw:sub(1, 1) ~= "{" then
		local parsed, err = meta.parse(raw)
		if not parsed then support.fail(err, 2) end
		return parsed
	end
	local available, json = pcall(require, "cjson")
	if not available then support.fail("JSON --meta requires LuaJIT's lua-cjson module") end
	local ok, values = pcall(json.decode, raw)
	if not ok or type(values) ~= "table" then support.fail("--meta needs a JSON object", 2) end
	local keys, parsed = {}, meta.empty()
	for key, value in pairs(values) do
		if type(key) ~= "string" or not meta.key(key) or type(value) ~= "string" then
			support.fail("--meta JSON requires metadata keys and string values", 2)
		end
		keys[#keys + 1] = key
	end
	table.sort(keys)
	for _, key in ipairs(keys) do meta.put(parsed, key, values[key]) end
	return parsed
end

local function apply_options(metadata, options)
	for _, raw in ipairs(options.metadata) do
		local extra = parse_meta(raw)
		for _, key in ipairs(extra.keys) do
			if key == "id" then support.fail("id is managed by plans", 2) end
			meta.put(metadata, key, extra.values[key])
		end
	end
	if options.context then meta.put(metadata, "context", options.context) end
	if options.tags then
		local tags, err = meta.tags(options.tags, true)
		if not tags then support.fail(err, 2) end
		meta.put(metadata, "tags", table.concat(tags, " "))
	end
end

local function checked_text(body, metadata, kind, options)
	if body:find("%c") or not body:match("%S") then support.fail("expected one nonempty item line", 2) end
	if kind == "idea" and plan.entry("- " .. body) ~= "idea" then
		support.fail("idea text must not start with a checkbox or malformed bracket", 2)
	end
	local required = options.commit_work or options.command == "promote"
	for _, key in ipairs(meta.dimensions) do
		local value = options[key] or metadata.values[key]
		if value then
			meta.put(metadata, key, meta.rating(key, value) or value)
		elseif kind == "idea" then
			-- Quick capture must not manufacture an estimate.
			meta.put(metadata, key, "?")
		end
	end
	for _, key in ipairs(metadata.keys) do
		local value = metadata.values[key]
		if value and (value:find(", ", 1, true) or value:find("%c") or value:match("^%s")
			or value:match("%s$") or value == "" or not ("(" .. value .. ")"):match("^%b()$")) then
			support.fail("invalid value for metadata key " .. key, 2)
		end
	end
	if not metadata.values.id then meta.put(metadata, "id", support.new_id()) end
	local issues = meta.issues(body, metadata, kind == "done", required)
	if #issues > 0 then support.fail(table.concat(issues, "\n"), 2) end
	return meta.format(body, metadata)
end

local function exactly_one(matches, lines, label)
	if #matches == 1 then return matches[1] end
	if #matches == 0 then support.fail("no matching " .. label) end
	io.stderr:write("plans: more than one matching ", label, "\n")
	for _, number in ipairs(matches) do io.stderr:write(number, ": ", lines[number], "\n") end
	os.exit(1)
end

-- Preserve bytes and line endings on unaffected lines, including CRLF files.
local function splice(raw, first, last, replacement)
	local starts, offset = {}, 1
	while offset <= #raw do
		starts[#starts + 1] = offset
		local newline = raw:find("\n", offset, true)
		offset = newline and newline + 1 or #raw + 1
	end
	local before = raw:sub(1, (starts[first] or #raw + 1) - 1)
	local after = raw:sub(starts[last + 1] or #raw + 1)
	if #replacement == 0 then return before .. after end
	local eol = raw:match("\r?\n") or "\n"
	if #before > 0 and before:sub(-1) ~= "\n" then before = before .. eol end
	return before .. table.concat(replacement, eol) .. eol .. after
end

local function save_recovery(path, before)
	local state = os.getenv("XDG_STATE_HOME")
		or (os.getenv("HOME") or support.fail("HOME or XDG_STATE_HOME is required for deletion recovery")) .. "/.local/state"
	local directory = support.join(state, "plans/deletions")
	local _, status = support.run("mkdir", "-p", "-m", "700", "--", directory)
	if status ~= 0 then support.fail("cannot create deletion recovery directory") end
	-- Use the existing safe writer inside the private directory. Include
	-- the original path and the original contents for exact restoration.
	local target = support.join(directory, support.new_id() .. ".backup")
	local ok, err = plan.write_file(target, path .. "\n" .. before, 384)
	if not ok then support.fail(err) end
	return target
end

local function add(options, lines, kinds, raw, path, exists)
	local body, metadata, err = meta.split(options.text)
	if err then support.fail(err, 2) end
	metadata = metadata or meta.empty()
	if metadata.values.id then support.fail("id is managed by plans", 2) end
	apply_options(metadata, options)
	local kind = options.commit_work and "open" or "idea"
	local item = (options.commit_work and "- [ ] " or "- ") .. checked_text(body, metadata, kind, options)
	local line, added = #lines + 1, {item}
	if options.subheading then
		if options.subheading:find("%c") or not options.subheading:match("%S") then
			support.fail("expected a one-line subheading", 2)
		end
		added = { "", "## " .. options.subheading, "", item }
	elseif options.existing_subheading then
		local matches, hits = {}, support.grep_lines(path, options.existing_subheading, true)
		for n, kind in ipairs(kinds) do
			if hits[n] and kind == "heading" and lines[n]:match("^##") then matches[#matches + 1] = n end
		end
		local section = exactly_one(matches, lines, "subheading")
		for n = section + 1, #lines do
			if kinds[n] == "heading" then line = n; break end
		end
		while line > section + 1 and kinds[line - 1] == "blank" do line = line - 1 end
		if line == section + 1 then added = {"", item} end
	end
	if not exists then table.insert(added, 1, "# PLAN") end
	return splice(raw, line, line - 1, added)
end

local function change(options, lines, kinds, raw, path)
	local hits = support.grep_lines(path, options.filter or options.id, true)
	local matches, items = {}, plan.items(lines, kinds)
	for _, item in ipairs(items) do
		if hits[item.first] then matches[#matches + 1] = item.first end
	end
	local number = exactly_one(matches, lines, "item")
	if options.command == "delete" then
		local replacement, selected, widths = {}, nil, {}
		for _, item in ipairs(items) do
			if item.first == number then selected = item end
			if selected and item.parent == selected then
				widths[#widths + 1] = {first = item.first, last = item.last, shift = item.indent - selected.indent}
			end
		end
		for _, subtree in ipairs(widths) do
			for n = subtree.first, subtree.last do
				if lines[n]:match("%S") then
					lines[n] = string.rep(" ", math.max(0, plan.indent_width(lines[n]) - subtree.shift))
						.. lines[n]:gsub("^[ \t]*", "")
				end
			end
		end
		for n = number + 1, selected.last do replacement[#replacement + 1] = lines[n] end
		return splice(raw, number, selected.last, replacement), true
	end

	local kind, original, prefix = plan.entry(lines[number])
	local body, metadata, err = meta.split(original)
	metadata = metadata or meta.empty()
	if options.command == "promote" or options.command == "demote" then
		if err then support.fail(err) end
		if options.command == "promote" then
			if kind ~= "idea" then support.fail("only an idea can be promoted") end
			kind = "open"
		else
			if kind ~= "open" then support.fail("only an open item can be demoted") end
			kind = "idea"
		end
	elseif options.command == "finish" then
		if err then support.fail(err) end
		if kind == "done" then support.fail("item is already complete") end
		if kind == "idea" then support.fail("promote the idea before finishing it") end
		meta.put(metadata, "done", support.now())
		-- Completion clears the block so the status is consistent.
		metadata.values.blocker = nil
		kind = "done"
	else
		local text, explicit, parse_error = meta.split(options.text or original)
		if parse_error then support.fail(parse_error, 2) end
		if err and not explicit then support.fail(err) end
		body = text
		if explicit then
			local existing_id, existing_done = metadata.values.id, metadata.values.done
			if explicit.values.id and explicit.values.id ~= existing_id then
				support.fail("cannot change an item's id", 2)
			end
			if existing_id and not explicit.values.id then meta.put(explicit, "id", existing_id) end
			if existing_done and not explicit.values.done then meta.put(explicit, "done", existing_done) end
			for _, key in ipairs(meta.dimensions) do
				if metadata.values[key] and not explicit.values[key] then meta.put(explicit, key, metadata.values[key]) end
			end
			metadata = explicit
		end
		apply_options(metadata, options)
	end
	local marker = kind == "done" and "[x] " or kind == "open" and "[ ] " or ""
	local updated = prefix .. marker .. checked_text(body, metadata, kind, options)
	return splice(raw, number, number, {updated})
end

local function add_id(line, id)
	local text, whitespace = line:match("^(.-)([ \t]*)$")
	local body, metadata = meta.split(text)
	if not metadata then
		local before, punctuation = text:match("^(.-)([.!?]+)$")
		if before then
			body, metadata = meta.split(before)
			if metadata then body = body .. punctuation end
		end
	end
	-- Keep legacy text even when its metadata cannot be parsed unambiguously.
	-- The new ID goes in a separate, well-formed suffix in this case.
	if not metadata then body, metadata = text, meta.empty() end
	meta.put(metadata, "id", id)
	return meta.format(body, metadata) .. whitespace
end

local function release_uuid_state(directory)
	if not directory then return end
	os.remove(support.join(directory, "sequence"))
	local ok, err = os.remove(directory)
	if not ok then support.fail(err) end
end

local function add_missing_ids(options, lines, kinds, raw)
	local changes, used, offset = {}, {}, 1
	local now
	for number, line in ipairs(lines) do
		local last = offset + #line - 1
		if plan.is_item(kinds[number]) then
			local body, metadata = meta.split(line)
			local id = meta.existing_id(line, metadata)
			if not id then
				if not now then
					now = dates.epoch_second(support.now(), os.time) or support.fail("cannot determine the migration time")
				end
				local done = kinds[number] == "done"
				local timestamp = dates.for_item(done and line or body, done,
					metadata and metadata.values.done, now, os.time)
				changes[#changes + 1] = {number = number, first = offset, last = last,
					text = line, timestamp = timestamp, done = done}
			elseif meta.id(id) then
				used[id:lower()] = true
			end
		end
		local newline = raw:find("\n", last + 1, true)
		offset = newline and newline + 1 or #raw + 1
	end

	local chunks, first, state_dir = {}, 1, nil
	for _, change in ipairs(changes) do
		local id = "<new UUIDv7>"
		if not options.dry_run then
			if change.timestamp and not state_dir then
				-- An explicit timestamp can rewind the live UUID counter.
				local scratch = os.getenv("TMPDIR")
				if not scratch or scratch == "" then scratch = "/tmp" end
				state_dir = support.checked("mktemp", "-d", support.join(scratch, "plans-uuidv7.XXXXXXXX"))
			end
			local err
			id, err = support.generate_id(change.timestamp and change.timestamp.ns, state_dir)
			if not id or used[id] then
				release_uuid_state(state_dir)
				support.fail(err or "uuidv7 returned a duplicate id: " .. id)
			end
			used[id] = true
		end
		change.text = add_id(change.text, id)
		chunks[#chunks + 1] = raw:sub(first, change.first - 1)
		chunks[#chunks + 1] = change.text
		first = change.last + 1
	end
	release_uuid_state(state_dir)
	chunks[#chunks + 1] = raw:sub(first)
	return table.concat(chunks), changes
end

local function report_ids(options, path, changes)
	if options.count then
		print(#changes)
	else
		for _, change in ipairs(changes) do
			io.write(path, ":", change.number, ": ", change.text, "\n")
		end
	end
	io.stdout:flush()
	for _, change in ipairs(changes) do
		if change.timestamp and (not options.count or not options.dry_run) then
			local label = options.dry_run and "UUIDv7 would use " or "UUIDv7 used "
			local kind = change.done and "completion date " or "inferred date "
			io.stderr:write(path, ":", change.number, ": ", label, kind, change.timestamp.source, "\n")
			if options.count then io.stderr:write("  ", change.text, "\n") end
		end
	end
end

function M.execute(options, path)
	-- Keep all plans mutations in this directory serialized without creating a
	-- lockfile. Read after locking, then atomically replace the canonical file.
	path = plan.realpath(path) or support.fail("cannot resolve plan " .. path)
	local fd
	if not options.dry_run then
		local directory = support.parent(path)
		fd = ffi.C.open(directory, 0)
		if fd < 0 or ffi.C.flock(fd, 2) ~= 0 then support.fail("cannot lock " .. directory) end
	end
	local exists = plan.realpath(path, true) ~= nil
	local lines, raw = {}, ""
	if exists then
		lines, raw = plan.read_lines(path)
		if not lines then support.fail(raw) end
	elseif options.command ~= "add" then
		support.fail("cannot read " .. path)
	end
	local kinds = plan.classify(lines)
	local next_text, deleted, changes
	if options.command == "add" then next_text = add(options, lines, kinds, raw, path, exists)
	elseif options.command == "add-missing-ids" then
		next_text, changes = add_missing_ids(options, lines, kinds, raw)
		if options.dry_run or #changes == 0 then
			if fd then ffi.C.close(fd) end
			return report_ids(options, path, changes)
		end
	else next_text, deleted = change(options, lines, kinds, raw, path) end

	local recovered
	if deleted then recovered = save_recovery(path, raw) end
	local _, current = plan.read_lines(path)
	if (exists and current ~= raw) or (not exists and plan.realpath(path, true)) then
		support.fail(path .. " changed during the edit")
	end
	local ok, err = plan.write_file(path, next_text)
	if not ok then support.fail(err) end
	ffi.C.close(fd)
	if recovered then io.stderr:write("plans: deletion recovery saved to ", recovered, "\n") end
	if changes then report_ids(options, path, changes) end
end

return M
