---
name: writing-lua
description: Write, edit, or review Lua and LuaJIT code, including scripts that embed text or generate source code.
---

# Writing Lua

## Long strings

Use `[=[` and `]=]` by default for every long-bracket string (Lua's heredoc-style literal). Never use the zero-equals `[[` and `]]` form. Lua ends the string at the first closing delimiter with the same number of equals signs, so embedded text such as nested indexing can close a zero-equals string early.

Scan the full payload for the closing delimiter. If it contains `]=]`, use `[==[` and `]==]`. Keep increasing the number of equals signs on both delimiters until the closing delimiter is absent from the payload.

```lua
local source = [=[return values[index[1]]]=]
local delimiter_example = [==[The text contains ]=] here.]==]
```

Long strings discard a newline immediately after the opener and normalize line endings. When exact bytes matter, read the payload as data or use byte escapes.
