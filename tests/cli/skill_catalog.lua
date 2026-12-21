-- Check exactly what a clean checkout exposes. Do not traverse symlinks into
-- private, project-owned or machine-local skills.
local json = require("cjson")
local inventory = assert(io.popen("git ls-files -s -z -- '*.md'"))
local files, roots = {}, {}
for mode, path in inventory:read("*a"):gmatch("(%d+) %x+ %d\t([^%z]+)%z") do
	files[path] = mode
	local dir = path:match("^([^/]+)/SKILL%.md$")
	if dir then roots[dir] = true end
end
inventory:close()
assert(next(roots), "no tracked skills found")

local function read(path)
	local file = assert(io.open(path))
	local contents = file:read("*a")
	file:close()
	return contents
end

local function require_tags(tags, path)
	local seen = {}
	for _, tag in ipairs(tags) do
		assert(type(tag) == "string" and tag:match("%S"), "empty tag in " .. path)
		assert(not seen[tag:lower()], "duplicate " .. tag .. " in " .. path)
		seen[tag:lower()] = true
	end
	assert(#tags >= 2, "missing discovery tags in " .. path)
end

local skills, refs = 0, 0
for dir in pairs(roots) do
	local entry, alias = dir .. "/SKILL.md", dir .. "/SKILL.frontmatter.md"
	assert(files[entry] == "100644", "native entry must be a regular file: " .. entry)
	local header = assert(read(entry):match("^%-%-%-\n(.-)\n%-%-%-\n"), entry)
	local tags = {}
	for tag in (header:match('\nmetadata:\n  tags: "([^"]+)"') or ""):gmatch("[^,]+") do
		tags[#tags + 1] = tag:match("^%s*(.-)%s*$")
	end
	require_tags(tags, entry)
	assert(files[alias] == "120000" and read(alias) == read(entry), "missing skill alias: " .. alias)
	skills = skills + 1
end

for path, mode in pairs(files) do
	local root, name = path:match("^([^/]+)/(.+)$")
	if roots[root] and name ~= "SKILL.md" and name ~= "SKILL.frontmatter.md" then
		if mode == "120000" then
			local canonical = path:gsub("%.md$", ".frontmatter.md")
			assert(files[canonical] == "100644" and read(path) == read(canonical), "broken legacy alias: " .. path)
		else
			assert(name:match("%.frontmatter%.md$"), "untagged reference: " .. path)
			local block = assert(read(path):match("^%-%-%-json\n(.-)\n%-%-%-\n"), path)
			local data = json.decode(block)
			assert(data.skill == root and data.description:match("%S"), "invalid reference: " .. path)
			require_tags(data.tags, path)
			refs = refs + 1
		end
	end
end
print(("PASS: %d searchable skills and %d references"):format(skills, refs))
