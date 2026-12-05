package.path = arg[1] .. "/?.lua;" .. package.path
local dates = require("plan_dates")

local now = 1796490000
local local_midnights = {
	["2024-03-04"] = 1709510400,
	["2025-02-03"] = 1738558800,
	["2026-12-04"] = 1796360400,
}
local function local_epoch(value)
	assert(value.hour == 0 and value.min == 0 and value.sec == 0, "expected local midnight")
	return assert(local_midnights[("%04d-%02d-%02d"):format(value.year, value.month, value.day)], "unexpected local date")
end

local function expect(text, done, field, ns, source)
	local result = dates.for_item(text, done, field, now, local_epoch)
	assert(result and result.ns == ns, "wrong timestamp for " .. text)
	assert(result.source == source, "wrong date source for " .. text)
end

expect("Requested 2026-12-04", false, nil, "1796360400000000000", "2026-12-04")
expect("Raised 2/3/25 (confirm 2025-02-03)", false, nil, "1738558800000000000", "2/3/25")
expect("Requested on 03/04/2024.", false, nil, "1709510400000000000", "03/04/2024")
expect("Requested on 2024/3/4.", false, nil, "1709510400000000000", "2024/3/4")
expect("Reviewed 2026-10-14 14:45 EDT", false, nil, "1792003500000000000", "2026-10-14 14:45 EDT")
expect("Reviewed 2026-10-14 then noted 2026-10-14T14:45:20Z", false, nil,
	"1791989120000000000", "2026-10-14T14:45:20Z")
expect("Requested 2024-03-04, archived 2025-02-03",
	true, "2026-12-04T17:52:31.275021030-05:00",
	"1796424751275021030", "2026-12-04T17:52:31.275021030-05:00")
expect("Completed the repair (commit abc1234; done 2026-10-14 14:45 EDT).",
	true, nil, "1792003500000000000", "2026-10-14 14:45 EDT")
expect("Completed on 12/4/26", true, nil, "1796360400000000000", "12/4/26")
expect("Shipped this (finished: 2025-02-03)", true, nil, "1738558800000000000", "2025-02-03")
expect("Discussed in [thread](docs/2024-03-04.md), requested 2025-02-03.",
	false, nil, "1738558800000000000", "2025-02-03")

for _, text in ipairs({
	"Requested 2024-03-04 or 2025-02-03",
	"Due on 2026-12-04",
	"Scheduled 2026-12-20T12:00:00Z",
	"Check test date `2024-03-04` and docs/2026-12-04",
	"See https://example.invalid/2026-12-04 and 2024-03-04.md",
	"Invalid date 2026-02-30",
	"Conflicting notes on 2026-10-14T14:45:20Z and 2026-10-14T15:45:20Z",
}) do
	assert(not dates.for_item(text, false, nil, now, local_epoch), "unexpected date for " .. text)
end
assert(not dates.for_item("Benchmarked on 2026-12-04", true, nil, now, local_epoch),
	"an unrelated date is not a completion date")
assert(not dates.for_item("Completed the repair (done 2026-10-14 14:45 CST).", true, nil, now, local_epoch),
	"an ambiguous timezone is not a local timestamp")
