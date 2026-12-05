local plan = require("plan_lib")
local meta = require("plan_meta")
local M = {}

function M.fail(message, status)
	io.stderr:write("plans: ", message, "\n")
	os.exit(status or 1)
end

function M.parent(path)
	local directory = path:match("^(.*)/[^/]+$") or "."
	return directory == "" and "/" or directory
end

function M.join(directory, relative)
	return directory:gsub("/$", "") .. "/" .. relative
end

function M.nearest()
	local directory = plan.realpath(".")
	while directory do
		local candidate = M.join(directory, "PLAN.md")
		if plan.realpath(candidate, true) then return candidate end
		if directory == "/" then break end
		directory = M.parent(directory)
	end
end

function M.quote(value)
	return "'" .. value:gsub("'", "'\\''") .. "'"
end

-- LuaJIT's io.popen close does not expose the child status consistently.
function M.capture(...)
	local command = table.concat({...}, " ")
	local pipe, err = io.popen(command .. [[; printf '\n%d' "$?"]], "r")
	if not pipe then M.fail(err) end
	local data = pipe:read("*a")
	pipe:close()
	local output, status = data:match("^(.*)\n(%d+)$")
	if not status then M.fail("could not read subprocess exit status") end
	return output, tonumber(status)
end

function M.run(...)
	local argv = {}
	for i, value in ipairs({...}) do argv[i] = M.quote(value) end
	return M.capture(table.concat(argv, " "))
end

function M.checked(...)
	local output, status = M.run(...)
	if status ~= 0 then M.fail((...) .. " exited with status " .. status) end
	return (output:gsub("%s+$", ""))
end

function M.grep_lines(path, filter, literal)
	local argv = {"rg", "--no-config", "--color=never", "--no-heading", "--no-filename",
		"--line-number", "--text"}
	if literal then argv[#argv + 1] = "-F" end
	local n = #argv
	argv[n + 1], argv[n + 2], argv[n + 3], argv[n + 4] = "-e", filter, "--", path
	local output, status = M.run(unpack(argv))
	if status > 1 then M.fail("rg could not filter " .. path) end
	local lines = {}
	for line in output:gmatch("[^\n]+") do
		local number = tonumber(line:match("^(%d+):"))
		if number then lines[number] = true end
	end
	return lines
end

function M.generate_id(epoch_ns, state_dir)
	local output, status
	if epoch_ns then
		output, status = M.run("env", "UUIDV7_STATE_DIR=" .. state_dir, "UUIDV7_NO_DAEMON=1", "uuidv7", epoch_ns)
	else
		output, status = M.run("uuidv7")
	end
	if status ~= 0 then return nil, "uuidv7 exited with status " .. status end
	local id = output:gsub("%s+$", "")
	if not meta.id(id) then return nil, "uuidv7 did not return one compact UUIDv7" end
	return id:lower()
end

function M.new_id()
	local id, err = M.generate_id()
	return id or M.fail(err)
end

function M.now()
	local now = M.checked("datetime", "--rfc3339")
	if not meta.timestamp(now) then M.fail("datetime did not return an RFC3339 timestamp") end
	return now
end

local dates = {}
function M.added_at(id)
	if not meta.id(id) then return "UNKNOWN" end
	if not dates[id] then
		local ns = M.checked("env", "UUIDV7_NS_EXTRACT_OK=1", "uuidv7", "--extract-timestamp-ns", id)
		if not ns:match("^%d+$") then M.fail("uuidv7 could not extract time for " .. id) end
		dates[id] = M.checked("datetime", "--rfc3339", "--from-epoch-ns", ns)
		if not meta.timestamp(dates[id]) then M.fail("datetime could not format time for " .. id) end
	end
	return dates[id]
end

function M.added_day(id)
	if not meta.id(id) then return end
	-- UUIDv7's first 48 bits are Unix milliseconds. Sub-millisecond
	-- precision cannot change the calendar day.
	local ms = tonumber(id:sub(1, 12), 16)
	return os.date("%Y-%m-%d", math.floor(ms / 1000))
end

return M
