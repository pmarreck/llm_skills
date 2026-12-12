local plan = require("plan_lib")
local meta = require("plan_meta")
local links = require("plans_links")
local support = require("plans_support")

local M = {}

function M.paths(path, local_only)
	local root = plan.realpath(path, true)
	if not root then support.fail("cannot read " .. path) end
	local paths, seen = {root}, {[root] = true}
	if local_only then return paths end
	local directory = support.parent(root)
	local prefix = support.join(directory, "")
	-- Prune ignored snapshot trees even when validating a project collection
	-- outside Git. Include file symlinks without walking directory symlinks.
	local args = {"fd", "--no-require-git", "--case-sensitive",
		"--exact", "--type", "file", "--type", "symlink", "--absolute-path",
		"--print0"}
	local home = os.getenv("HOME")
	if home and (directory == plan.realpath(home, true)
		or directory == plan.realpath(support.join(home, "Code"), true)) then
		-- Keep broad collection scans to the plan and immediate checkouts.
		args[#args + 1] = "--max-depth=2"
	end
	args[#args + 1], args[#args + 2], args[#args + 3] = "--", "PLAN.md", directory
	local data, status = support.run(unpack(args))
	if status ~= 0 then support.fail("could not enumerate child plans") end
	for found in data:gmatch("([^%z]+)%z") do
		local canonical = plan.realpath(found, true)
		if not canonical then
			paths[#paths + 1] = found
		elseif canonical:sub(1, #prefix) == prefix and not seen[canonical] then
			paths[#paths + 1], seen[canonical] = canonical, true
		end
	end
	table.sort(paths)
	return paths
end

local function verify_url(uri)
	local args = { "curl", "-q", "--silent", "--show-error", "--location", "--max-redirs", "5",
		"--globoff", "--connect-timeout", "3", "--max-time", "8", "--proto", "=http,https",
		"--proto-redir", "=http,https", "--output", "/dev/null", "--write-out", "%{http_code}" }
	local function send(...)
		local argv = {}
		for _, arg in ipairs(args) do argv[#argv + 1] = arg end
		for _, arg in ipairs({...}) do argv[#argv + 1] = arg end
		argv[#argv + 1], argv[#argv + 2] = "--", uri
		local output, status = support.run(unpack(argv))
		return tonumber(output), status
	end
	local code, status = send("--head")
	if status == 0 and (code == 403 or code == 405 or code == 501) then
		code, status = send("--range", "0-0", "--max-filesize", "1048576")
		-- The response headers are sufficient when curl rejects a large body.
		if status == 63 and code and code >= 200 and code < 300 then return true end
	end
	if status ~= 0 or not code then return nil, "could not verify URL (curl " .. status .. ")" end
	if code >= 200 and code < 400 then return true end
	return nil, "URL returned HTTP " .. code
end

function M.execute(options, path)
	local paths = M.paths(path, options.local_only)
	local failures, ids, urls, unrated = 0, {}, {}, 0
	for _, child in ipairs(paths) do
		local function issue(number, message)
			io.stderr:write(child, ":", number, ": ", message, "\n")
			failures = failures + 1
		end
		local lines, err = plan.read_lines(child)
		if not lines then
			issue(0, err)
		else
			for n, kind in ipairs(plan.classify(lines)) do
				local line = lines[n]
				if plan.is_item(kind) then
					local _, text = plan.entry(line)
					local body, metadata, malformed = meta.split(text)
					if malformed then issue(n, malformed) end
					if not meta.rated(metadata and metadata.values or {}) then unrated = unrated + 1 end
					for _, problem in ipairs(meta.issues(body, metadata, kind == "done", options.strict)) do issue(n, problem) end
					local id = metadata and metadata.values.id
					if meta.id(id) then
						id = id:lower()
						if ids[id] then issue(n, "duplicate id also at " .. ids[id])
						else ids[id] = child .. ":" .. n end
					end
					for _, span in ipairs(links.spans(text)) do
						local uri, invalid = links.target(span.value, support.parent(child))
						if invalid and span.strict then issue(n, invalid .. " (" .. span.value .. ")") end
						if uri and uri:match("^https?://") then
							local visited = urls[uri]
							if not visited then
								local _, problem = verify_url(uri)
								visited = {problem = problem}
								urls[uri] = visited
							end
							if visited.problem then issue(n, visited.problem .. " (" .. uri .. ")") end
						end
					end
				elseif kind ~= "heading" and kind ~= "preamble" and kind ~= "blank" then
					issue(n, "unexpected " .. kind .. " in a one-line plan")
				end
			end
		end
	end
	if failures > 0 then support.fail(failures .. " validation issue(s) in " .. #paths .. " plan(s)") end
	if unrated > 0 then
		io.stderr:write("plans: ", unrated, " unrated item(s). Use plans --all --unrated or validate --strict for details.\n")
	end
	print("Validated " .. #paths .. (#paths == 1 and " plan" or " plans"))
end

return M
