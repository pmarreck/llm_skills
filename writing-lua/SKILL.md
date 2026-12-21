---
name: writing-lua
description: Write, edit, or review Lua and LuaJIT code, including scripts that embed text or generate source code.
metadata:
  tags: "writing-lua, skill, Lua, LuaJIT, strings, heredoc, scripting"
---

# Writing Lua

## Long strings

Use `[=[` and `]=]` by default for every long-bracket string (Lua's heredoc-style literal). Never use the zero-equals `[[` and `]]` form. Lua ends the string at the first closing delimiter with the same number of equals signs, so embedded text such as nested indexing can close a zero-equals string early.

Scan the full payload for the closing delimiter. If it contains `]=]`, try `[==[` and `]==]`. Keep adding an equals sign to both delimiters whenever the candidate would close the string early.

A payload ending in `]=` can also close a one-equals string early by combining with the first `]` of the delimiter. When generating a literal, append the candidate closing delimiter to the payload and use the first level where that delimiter's first occurrence starts just after the payload.

```lua
local source = [=[return values[index[1]]]=]
local delimiter_example = [==[The text contains ]=] here.]==]
local suffix_example = [==[The text ends with ]=]==]
```

Long strings discard a newline immediately after the opener and normalize line endings. When exact bytes matter, read the payload as data or use byte escapes.
