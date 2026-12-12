local ffi = require("ffi")
local plan = require("plan_lib")
local meta = require("plan_meta")
local support = require("plans_support")
local links = require("plans_links")
local parent, join = support.parent, support.join
local M = {}

local function read_tree(source_lines, path)
	local roots = {}
	for _, item in ipairs(plan.items(source_lines, plan.classify(source_lines))) do
		local _, text = plan.entry(source_lines[item.first])
		item.text = text
		item.body, item.metadata = meta.split(item.text)
		item.path = path
		item.children = {}
		local siblings = item.parent and item.parent.children or roots
		siblings[#siblings + 1] = item
	end
	return roots
end

local function visit(items, fn)
	for _, item in ipairs(items) do
		fn(item)
		visit(item.children, fn)
	end
end

local function decode_link(link)
	return (link:gsub("%%(%x%x)", function(byte) return string.char(tonumber(byte, 16)) end))
end

local function project_links(item_text)
	local links = {}
	local function add(link)
		link = decode_link(link:match("^[^#]+") or ""):gsub("^%./", "")
		if link:sub(-8) == "/PLAN.md" then links[#links + 1] = link end
	end
	local bare_text = item_text:gsub("%[[^%]]*%]%(([^)]*)%)", function(link)
		add(link:match("^<([^>]+)>") or link:match("^%S+") or "")
		return " "
	end)
	for link in bare_text:gmatch("([%w_./%-]+/PLAN%.md)%f[^%w_.%-]") do add(link) end
	return links
end

local function expand(items, directory, seen)
	local candidates, by_name = {}, {}
	local base = join(directory, "")
	local function resolve(relative)
		if by_name[relative] ~= nil then return by_name[relative] or nil end
		local resolved
		if relative:sub(1, 1) ~= "/" and not relative:find("[%z%c:]")
			and not ("/" .. relative):find("/../", 1, true) then
			resolved = plan.realpath(join(directory, relative), true)
		end
		-- Expand child checkouts only. A link or alias pointing outside this
		-- plan's directory must not walk into a sibling or back to an ancestor.
		if resolved and resolved:sub(1, #base) == base
			and resolved:sub(#base + 1):find("/", 1, true) then
			by_name[relative] = resolved
			return resolved
		end
		by_name[relative] = false
	end

	local function associate(item, relative, explicit)
		local resolved = resolve(relative)
		if not resolved or seen[resolved] then return end
		local previous = candidates[resolved]
		if previous and (previous.explicit or not explicit) then return end
		local candidate = { path = resolved, label = parent(relative), explicit = explicit }
		item.projects = item.projects or {}
		item.projects[#item.projects + 1] = candidate
		candidates[resolved] = candidate
	end

	visit(items, function(item)
		-- Merely considering a project cannot import its backlog.
		if item.kind ~= "open" then return end
		local links = project_links(item.text)
		if #links > 0 then
			for _, link in ipairs(links) do associate(item, link, true) end
			return
		end
		local inferred, inferred_path
		for word in item.body:gmatch("[%w_./%-]+") do
			-- Ignore URL/path fragments and sentence punctuation. Match an
			-- entire checkout name, never a substring of a longer name.
			word = word:gsub("%.$", "")
			if word:match("^[%w_][%w_.%-]*$") then
				local relative = word .. "/PLAN.md"
				local resolved = resolve(relative)
				if resolved then
					if inferred_path and inferred_path ~= resolved then return end
					inferred, inferred_path = relative, resolved
				end
			end
		end
		if inferred then associate(item, inferred, false) end
	end)

	visit(items, function(item)
		if not item.projects then return end
		for _, candidate in ipairs(item.projects) do
			if candidates[candidate.path] == candidate and not seen[candidate.path] then
				seen[candidate.path] = true
				local child_lines, err = plan.read_lines(candidate.path)
				if child_lines then
					candidate.items = read_tree(child_lines, candidate.path)
					expand(candidate.items, parent(candidate.path), seen)
				else
					io.stderr:write("plans: ", err, "\n")
				end
			end
		end
	end)
end

local terminal = ffi.C.isatty(1) == 1 and os.getenv("TERM") ~= "dumb"
local color = terminal and not os.getenv("NO_COLOR")
local locale = os.getenv("LC_ALL") or os.getenv("LC_CTYPE") or os.getenv("LANG")
local unicode = terminal and (not locale or locale == "" or locale:lower():match("utf%-?8"))
local function paint(code, value)
	return color and ("\27[" .. code .. "m" .. value .. "\27[0m") or value
end

local function safe(text)
	return (text:gsub("[%z\1-\8\11-\31\127]", "?"))
end

local printed_heading = false
local function heading(indent, text)
	if printed_heading then io.write("\n") end
	io.write(indent, paint("1;36", (terminal and "" or "## ") .. safe(text)), "\n")
	printed_heading = true
end

local function write_item(item, indent, options)
	local content = links.render(item.text, parent(item.path), terminal, color)
	local values = item.metadata and item.metadata.values or {}
	local timestamp = options.added_at and support.added_at(values.id) .. " " or ""
	if item.matches then
		local marker = item.done and (unicode and "✓ " or "- [x] ")
			or item.kind == "idea" and (unicode and "• " or "- ")
			or (unicode and "◻ " or "- [ ] ")
		local shade = item.done and "32" or item.kind == "idea" and "36" or "33"
		io.write(indent, timestamp, paint(shade, marker), content, "\n")
	else
		io.write(indent, timestamp, paint("2", unicode and "› " or "> "), content, "\n")
	end
end

local function render(items, depth, show_sections, options)
	local indent = string.rep("  ", depth)
	local section
	for _, item in ipairs(items) do
		if item.visible then
			if show_sections and item.section ~= section and item.section then
				heading(indent, item.section)
			end
			section = item.section
			write_item(item, indent, options)
			render(item.children, depth + 1, false, options)
			for _, project in ipairs(item.projects or {}) do
				if project.visible then
					heading(indent .. "  ", project.label .. "/PLAN.md")
					render(project.items, depth + 2, true, options)
				end
			end
		end
	end
end


local function ordered_rows(items, options)
	local rows, older = {}, {}
	local relative_age = options.stale == true
	local function collect(nodes)
		for _, item in ipairs(nodes) do
			if item.matches then
				item.order = #rows + #older + 1
				if relative_age and item.age >= 28 then older[#older + 1] = item
				else rows[#rows + 1] = item end
			end
			collect(item.children)
			for _, project in ipairs(item.projects or {}) do
				if project.visible then collect(project.items) end
			end
		end
	end
	collect(items)
	local function print_rows(rows)
		if options.filter_tags then
			table.sort(rows, function(a, b)
				if a.score == b.score then return a.order < b.order end
				return a.score > b.score
			end)
		end
		for _, item in ipairs(rows) do write_item(item, "", options) end
	end
	if options.stale then
		if #rows > 0 then heading("", relative_age and "Over 1 week old" or "Older than " .. options.stale) end
		print_rows(rows)
		if #older > 0 then
			heading("", "Over 1 month old")
			print_rows(older)
		end
	else
		print_rows(rows)
	end
end

function M.execute(options, path)
	local lines, err = plan.read_lines(path)
	if not lines then support.fail(err) end
	local canonical = plan.realpath(path, true) or path
	local roots = read_tree(lines, canonical)
	if not options.local_only then expand(roots, parent(canonical), {[canonical] = true}) end
	local tags, today, cutoff, hits = nil, nil, nil, {}
	if options.filter_tags then
		local problem
		tags, problem = meta.tags(options.filter_tags, true)
		if not tags then support.fail(problem, 2) end
	end
	if options.stale == true then today = meta.ordinal(support.now():sub(1, 10))
	elseif options.stale then cutoff = meta.ordinal(options.stale) end

	local count = 0
	local function select(items)
		local any = false
		for _, item in ipairs(items) do
			local values = item.metadata and item.metadata.values or {}
			local matches = options.mode == "all" or options.mode == item.kind
			if options.unrated then matches = matches and not meta.rated(values) end
			if options.missing_ids then
				matches = matches and not meta.existing_id(item.text, item.metadata)
			end
			if options.blocked then matches = matches and not item.done and values.blocker ~= nil end
			if options.id then matches = matches and item.text:find(options.id, 1, true) ~= nil end
			if options.filter then
				if not hits[item.path] then hits[item.path] = support.grep_lines(item.path, options.filter) end
				matches = matches and hits[item.path][item.first] == true
			end
			if tags then
				local _, set = meta.tags(values.tags or "")
				item.score = 0
				if type(set) == "table" then
					for _, tag in ipairs(tags) do if set[tag] then item.score = item.score + 1 end end
				end
				matches = matches and item.score > 0
			end
			if options.stale then
				local day = support.added_day(values.id)
				local ordinal = day and meta.ordinal(day)
				item.age = today and ordinal and today - ordinal
				local stale = (cutoff and ordinal and ordinal < cutoff) or (item.age and item.age >= 7)
				matches = matches and not item.done and stale == true
			end
			item.matches = matches
			if matches then count = count + 1 end
			local visible = select(item.children) or item.matches
			for _, project in ipairs(item.projects or {}) do
				project.visible = project.items and select(project.items)
				visible = visible or project.visible
			end
			item.visible = visible
			any = any or visible
		end
		return any
	end

	local visible = select(roots)
	if options.count then
		print(count)
	elseif visible then
		if tags or options.stale then ordered_rows(roots, options)
		else render(roots, 0, true, options) end
	end
end

return M
