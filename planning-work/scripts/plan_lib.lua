-- Shared line classifier, item tree and safe file writes for the
-- planning-work scripts. Lint, unwrap and retire agree on one grammar.
local ffi = require("ffi")
ffi.cdef [=[
int mkstemp(char *template);
long write(int fd, const void *buf, unsigned long count);
int fsync(int fd);
int close(int fd);
int unlink(const char *path);
char *realpath(const char *path, char *resolved);
void free(void *ptr);
char *strerror(int errnum);
int chmod(const char *path, unsigned int mode);
unsigned int umask(unsigned int mask);
]=]

local M = {}

function M.read_lines(path)
	local f, err = io.open(path, "rb")
	if not f then return nil, err end
	local text = f:read("*a")
	f:close()
	if not text then return nil, "cannot read " .. path end
	local lines = {}
	local normalized = text:gsub("\r\n", "\n")
	local offset = 1
	while offset <= #normalized do
		-- Plain separator search visits each byte once. An unanchored pattern
		-- rescans suffixes quadratically when a long line lacks a terminator.
		local newline = normalized:find("\n", offset, true)
		if not newline then
			lines[#lines + 1] = normalized:sub(offset)
			break
		end
		lines[#lines + 1] = normalized:sub(offset, newline - 1)
		offset = newline + 1
	end
	return lines, text
end

local function errstr()
	return ffi.string(ffi.C.strerror(ffi.errno()))
end

-- Permission bits of an existing file (Linux and macOS stat), or nil.
local function file_mode(path)
	local q = "'" .. path:gsub("'", "'\\''") .. "'"
	for _, cmd in ipairs({ "stat -c %a " .. q, "stat -f %Lp " .. q }) do
		local p = io.popen(cmd .. " 2>/dev/null")
		if p then
			local out = p:read("*l")
			p:close()
			if out and out:match("^[0-7]+$") then return tonumber(out, 8) end
		end
	end
	return nil
end

-- Replace the file behind path with content atomically. Symlinks are followed
-- (the link stays, its target is replaced) and the target keeps its
-- permission bits; a new file gets the umask default. A unique mkstemp file
-- in the target's directory takes every checked write, fsync and close, then
-- is renamed over the target. On any failure the temporary file is removed,
-- the target is untouched, and (nil, message) is returned. Linux and macOS.
function M.write_file(path, content, new_mode)
	path = M.realpath(path)
	if not path then return nil, "cannot resolve the directory of the output file" end
	local mode
	local existing = io.open(path, "rb")
	if existing then
		existing:close()
		mode = file_mode(path)
		if not mode then return nil, "cannot read the permission bits of " .. path end
	else
		local mask = ffi.C.umask(0)
		ffi.C.umask(mask)
		mode = new_mode or bit.band(0x1b6, bit.bnot(mask)) -- 0666 & ~umask
	end
	local dir = path:match("^(.*)/[^/]*$") or "."
	local template = ffi.new("char[?]", #dir + 32)
	ffi.copy(template, dir .. "/.plan-tmp.XXXXXX")
	local fd = ffi.C.mkstemp(template)
	if fd < 0 then return nil, "cannot create a temporary file in " .. dir .. ": " .. errstr() end
	local tmp = ffi.string(template)
	local function abort(msg)
		ffi.C.close(fd)
		ffi.C.unlink(tmp)
		return nil, msg
	end
	local off = 0
	while off < #content do
		local n = ffi.C.write(fd, ffi.cast("const char *", content) + off, #content - off)
		if n <= 0 then return abort("cannot write " .. tmp .. ": " .. errstr()) end
		off = off + tonumber(n)
	end
	if ffi.C.fsync(fd) ~= 0 then return abort("cannot sync " .. tmp .. ": " .. errstr()) end
	if ffi.C.close(fd) ~= 0 then
		ffi.C.unlink(tmp)
		return nil, "cannot close " .. tmp .. ": " .. errstr()
	end
	if ffi.C.chmod(tmp, mode) ~= 0 then
		ffi.C.unlink(tmp)
		return nil, "cannot set permissions on " .. tmp .. ": " .. errstr()
	end
	local ok, err = os.rename(tmp, path)
	if not ok then
		ffi.C.unlink(tmp)
		return nil, "cannot replace " .. path .. ": " .. tostring(err)
	end
	return true
end

function M.join_lines(lines)
	return table.concat(lines, "\n") .. (#lines > 0 and "\n" or "")
end

-- Canonical absolute path, following symlinks. For a file that does not exist
-- yet, the directory is resolved and the name appended unless must_exist.
function M.realpath(path, must_exist)
	local r = ffi.C.realpath(path, nil)
	if r ~= nil then
		local s = ffi.string(r)
		ffi.C.free(r)
		return s
	end
	if must_exist then return nil end
	local dir, name = path:match("^(.*)/([^/]*)$")
	if not dir then dir, name = ".", path end
	if dir == "" then dir = "/" end
	r = ffi.C.realpath(dir, nil)
	if r == nil then return nil end
	local s = ffi.string(r)
	ffi.C.free(r)
	return s .. "/" .. name
end

-- Visual indentation width, tabs counted as 4 columns.
function M.indent_width(line)
	local ws = line:match("^[ \t]*")
	local w = 0
	for c in ws:gmatch(".") do w = w + (c == "\t" and 4 or 1) end
	return w
end

function M.is_item(kind)
	return kind == "open" or kind == "done" or kind == "idea"
end

-- A malformed checkbox must never quietly disappear from the open list.
-- Permit a Markdown link at the start of an idea.
function M.entry(line)
	local prefix, text = line:match("^([ \t]*[-*+] +)(%S.*)$")
	if prefix then
		local box, body = text:match("^%[([ xX])%] +(%S.*)$")
		if box then return box == " " and "open" or "done", body, prefix end
		if text:sub(1, 1) ~= "[" or text:match("^%b[]%b()") then
			return "idea", text, prefix
		end
	end
	if line:match("^[ \t]*[-*+]%s") or line:match("^[ \t]*[-*+]$") then return "bullet" end
	if line:match("^[ \t]*%d+[.)] ") then return "bullet" end
	return nil
end

-- Classifies every line of a plan. Returns an array of kinds:
-- heading, preamble, blank, idea, open, done, continuation, bullet, prose, quote, fence.
function M.classify(lines)
	local kinds = {}
	local in_fence, seen_section, prev_listy = false, false, false
	for i, line in ipairs(lines) do
		local kind
		if line:match("^[ \t]*```") or line:match("^[ \t]*~~~") then
			kind, in_fence = "fence", not in_fence
		elseif in_fence then
			kind = "fence"
		elseif line:match("^%s*$") then
			kind = "blank"
		elseif line:match("^#+ ") or line:match("^#+$") then
			kind = "heading"
			if line:match("^##") then seen_section = true end
		else
			kind = M.entry(line)
			if not kind then
				-- Wrapped item text may begin with ">" (e.g. ">2% of blocks"), so an
				-- indented line after list content is a continuation, not a quote.
				if prev_listy and line:match("^[ \t]") then
					kind = "continuation"
				elseif line:match("^[ \t]*>") then
					kind = "quote"
				elseif not seen_section then
					kind = "preamble"
				else
					kind = "prose"
				end
			end
		end
		kinds[i] = kind
		if kind ~= "blank" then
			prev_listy = M.is_item(kind) or kind == "bullet" or kind == "continuation"
		else
			prev_listy = false
		end
	end
	return kinds
end

-- Items as a tree. Each item spans its line plus every following
-- line indented deeper than it, including blank lines that sit between such
-- lines, so a subtree is never split at a blank separator.
function M.items(lines, kinds)
	local items, section, stack = {}, nil, {}
	for n, line in ipairs(lines) do
		local k = kinds[n]
		if k == "heading" then
			section = line:gsub("^#+%s*", "")
			stack = {}
		elseif M.is_item(k) then
			local w = M.indent_width(line)
			while #stack > 0 and stack[#stack].indent >= w do table.remove(stack) end
			local item = { first = n, last = n, indent = w, kind = k, done = (k == "done"), section = section,
				parent = stack[#stack], open_below = false }
			items[#items + 1] = item
			stack[#stack + 1] = item
		end
	end
	for _, item in ipairs(items) do
		local n, last = item.first + 1, item.first
		while n <= #lines do
			local k = kinds[n]
			if k == "heading" then break end
			if k == "blank" then
				local m = n + 1
				while m <= #lines and kinds[m] == "blank" do m = m + 1 end
				if m > #lines or kinds[m] == "heading" or M.indent_width(lines[m]) <= item.indent then break end
				n = m
			elseif M.indent_width(lines[n]) > item.indent then
				last = n
				n = n + 1
			else
				break
			end
		end
		item.last = last
		-- An idea must survive retirement of its completed ancestors too.
		if not item.done then
			local p = item.parent
			while p do p.open_below = true; p = p.parent end
		end
	end
	return items
end

-- The items plan-retire may move, in file order: completed items with no open
-- descendant whose nearest completed-and-unblocked ancestor (if any) is not
-- itself movable (then they travel inside that ancestor). Also returns the
-- number of completed items blocked by an open descendant.
function M.retirable(items)
	local out, blocked = {}, 0
	for _, item in ipairs(items) do
		if item.done then
			if item.open_below then
				blocked = blocked + 1
			else
				local inside = false
				local p = item.parent
				while p do
					if p.done and not p.open_below then inside = true end
					p = p.parent
				end
				if not inside then out[#out + 1] = item end
			end
		end
	end
	return out, blocked
end

return M
