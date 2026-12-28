# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT

module anomalous.rite.covenant_plan

import nil.std.core
import nil.std.io
import nil.std.system
import nil.std.text

struct package_row
    name: text
    version: text
    abi: text
    requirements: text
    encoded: text
end struct

struct generation
    environment: text
    channel: text
    platform: text
    sequence: i64
    rows: array<package_row>
end struct

fn is_digit(ch: i64) -> bool
    return ch >= 48 and ch <= 57
end fn

fn identifier(s: text) -> bool
    if s.len() == 0 or s.len() > 64 then return false end if
    let mut pos: i64 = 0
    while pos < s.len()
        let ch = byte_at(s, pos)
        if ch < 97 or ch > 122 then
            if pos == 0 or (ch != 45 and not is_digit(ch)) then return false end if
        end if
        pos = pos + 1
    end while
    return true
end fn

fn valid_digest(s: text) -> bool
    if s.len() != 64 then return false end if
    let mut pos: i64 = 0
    while pos < 64
        let ch = byte_at(s, pos)
        if not is_digit(ch) and (ch < 97 or ch > 102) then return false end if
        pos = pos + 1
    end while
    return true
end fn

fn decimal(s: text) -> bool
    if s.len() == 0 or byte_at(s, 0) == 48 then return false end if
    let mut pos: i64 = 0
    while pos < s.len()
        if not is_digit(byte_at(s, pos)) then return false end if
        pos = pos + 1
    end while
    return true
end fn

fn bounded(s: text, maximum: i64) -> i64
    if s.len() > 10 or not decimal(s) then return 0 end if
    let n = Convert.try_to_i64(s).unwrap_or(0)
    if n > maximum then return 0 end if
    return n
end fn

fn valid_version(s: text) -> bool
    if not starts_with(s, "v") then return false end if
    let parts = split_n(remove_prefix(s, "v"), "-rc.", 3)
    if parts.length() > 2 or not decimal(parts.get(0).unwrap()) then return false end if
    if parts.length() == 1 then return true end if
    return decimal(parts.get(1).unwrap())
end fn

# All keys are ASCII. Compare digits without converting an arbitrary release
# number to a machine integer. A final release follows all its candidates.
fn before(a: text, b: text) -> bool
    let mut pos: i64 = 0
    while pos < a.len() and pos < b.len()
        let left = byte_at(a, pos)
        let right = byte_at(b, pos)
        if left != right then return left < right end if
        pos = pos + 1
    end while
    return a.len() < b.len()
end fn

fn smaller(a: text, b: text) -> bool
    if a.len() != b.len() then return a.len() < b.len() end if
    return before(a, b)
end fn

fn older(a: text, b: text) -> bool
    let left = split_n(a, "-rc.", 2)
    let right = split_n(b, "-rc.", 2)
    let major_a = left.get(0).unwrap()
    let major_b = right.get(0).unwrap()
    if major_a != major_b then return smaller(major_a, major_b) end if
    if left.length() == 1 then return false end if
    if right.length() == 1 then return true end if
    return smaller(left.get(1).unwrap(), right.get(1).unwrap())
end fn

fn find_package(rows: array<package_row>, name: text) -> i64
    let mut low: i64 = 0
    let mut high: i64 = rows.len()
    while low < high
        let middle = (low + high) / 2
        let key = rows[middle].name
        if key == name then return middle end if
        if before(key, name) then low = middle + 1 else high = middle end if
    end while
    return -1
end fn

# Index each edge once. Drain the ready queue without recursion, including
# components outside the first connected subgraph.
fn graph_error(rows: array<package_row>) -> text
    let pending: array<i64> = []
    let heads: array<i64> = []
    let seen: array<i64> = []
    let dependent: array<i64> = []
    let next_edge: array<i64> = []
    let ready: array<i64> = []
    for row in rows
        heads.push(-1)
        seen.push(-1)
        pending.push(0)
    end for
    let mut i: i64 = 0
    while i < rows.len()
        let row = rows[i]
        if row.requirements != "-" then
            let needs = split_n(row.requirements, ",", 129)
            if needs.length() > rows.len() then return "too many requirements for " + row.name end if
            let mut pos: i32 = 0
            while pos < needs.length()
                let pair = split_n(needs.get(pos).unwrap(), "@", 3)
                if pair.length() != 2 then return "invalid requirement for " + row.name end if
                let key = pair.get(0).unwrap()
                let abi = pair.get(1).unwrap()
                if not identifier(key) or not identifier(abi) then return "invalid requirement for " + row.name end if
                let idx = find_package(rows, key)
                if idx < 0 then return row.name + " requires missing package " + key end if
                if seen[idx] == i then return "duplicate requirement for " + row.name end if
                if rows[idx].abi != abi then return row.name + " requires " + key + "@" + abi end if
                seen[idx] = i
                next_edge.push(heads[idx])
                heads[idx] = dependent.len()
                dependent.push(i)
                pending[i] = pending[i] + 1
                pos = pos + 1
            end while
        end if
        if pending[i] == 0 then ready.push(i) end if
        i = i + 1
    end while
    let mut cursor: i64 = 0
    while cursor < ready.len()
        let mut edge = heads[ready[cursor]]
        while edge >= 0
            let idx = dependent[edge]
            pending[idx] = pending[idx] - 1
            if pending[idx] == 0 then ready.push(idx) end if
            edge = next_edge[edge]
        end while
        cursor = cursor + 1
    end while
    if cursor != rows.len() then return "dependency cycle" end if
    return ""
end fn

fn read_generation(path: text) -> Result<generation, text>
    let file_data = read_regular_bytes(path, 65536)
    if file_data.is_error() then return Result.Error("expected a regular manifest of at most 65536 bytes") end if
    let data = file_data.unwrap()
    if data.len() == 0 then return Result.Error("empty manifest") end if
    for octet in data
        let ch = octet as i64
        if ch != 10 and (ch < 32 or ch > 126) then return Result.Error("expected printable ASCII and LF") end if
    end for
    let source = from_bytes(data)
    if not nil.std.text::ends_with(source, "\n") then return Result.Error("missing final LF") end if
    let lines = split_n(source, "\n", 131)
    if lines.length() < 3 or lines.length() > 130 then return Result.Error("expected 1 to 128 packages") end if
    let header = split_n(lines.get(0).unwrap(), " ", 6)
    if header.length() != 5 or header.get(0).unwrap() != "covenant-1" then return Result.Error("invalid header") end if
    let environment = header.get(1).unwrap()
    let channel = header.get(2).unwrap()
    let platform = header.get(3).unwrap()
    let sequence = bounded(header.get(4).unwrap(), 2147483647)
    if not identifier(environment) or not identifier(channel) or not identifier(platform) or sequence == 0 then
        return Result.Error("invalid scope or sequence")
    end if
    let rows: array<package_row> = []
    let mut line: i32 = 1
    let mut previous = ""
    while line < lines.length() - 1
        let encoded = lines.get(line).unwrap()
        let fields = split_n(encoded, " ", 7)
        if fields.length() != 6 then return Result.Error("expected six fields per package") end if
        let name = fields.get(0).unwrap()
        if not identifier(name) or not before(previous, name) then return Result.Error("invalid or unordered package name") end if
        let version = fields.get(1).unwrap()
        let abi = fields.get(2).unwrap()
        if not valid_version(version) or not identifier(abi) then return Result.Error("invalid version or ABI for " + name) end if
        if bounded(fields.get(3).unwrap(), 536870912) == 0 or not valid_digest(fields.get(4).unwrap()) then
            return Result.Error("invalid size or digest for " + name)
        end if
        rows.push(package_row { name: name, version: version, abi: abi, requirements: fields.get(5).unwrap(), encoded: encoded })
        previous = name
        line = line + 1
    end while
    let reason = graph_error(rows)
    if reason != "" then return Result.Error(reason) end if
    return Result.Ok(generation { environment: environment, channel: channel, platform: platform, sequence: sequence, rows: rows })
end fn

fn refuse(reason: text) -> i32
    write_error("covenant-plan refused " + reason + "\n")
    return 1
end fn

fn number(n: i64) -> text
    return Convert.i64_to_text(n)
end fn

fn transition(current: generation, wanted: generation, rollback: bool) -> i32
    if current.environment != wanted.environment or current.platform != wanted.platform or current.channel != wanted.channel then
        return refuse("different environment, channel or platform")
    end if
    if not rollback and wanted.sequence <= current.sequence then return refuse("sequence must advance") end if

    # Buffer the explanation until the entire transition passes. A later
    # refusal must not leave a partial list of apparently allowed actions.
    let actions: array<text> = []
    let mut additions: i64 = 0
    let mut changes: i64 = 0
    let mut kept: i64 = 0
    let mut removals: i64 = 0
    for row in wanted.rows
        let idx = find_package(current.rows, row.name)
        if idx < 0 then
            actions.push("add " + row.name + " " + row.version)
            additions = additions + 1
        else
            let old = current.rows[idx]
            if row.encoded == old.encoded then
                actions.push("keep " + row.name + " " + row.version)
                kept = kept + 1
            else
                if not rollback then
                    if row.version == old.version then return refuse("changed package at the same version for " + row.name) end if
                    if older(row.version, old.version) then return refuse("downgrade of " + row.name) end if
                end if
                actions.push("change " + row.name + " " + old.version + " -> " + row.version)
                changes = changes + 1
            end if
        end if
    end for
    for old in current.rows
        if find_package(wanted.rows, old.name) < 0 then
            actions.push("remove " + old.name + " " + old.version)
            removals = removals + 1
        end if
    end for
    for action in actions
        println(action)
    end for
    let operation = if rollback then "rollback" else "plan"
    println(operation + " " + number(current.sequence) + " -> " + number(wanted.sequence) +
        " | add " + number(additions) + " change " + number(changes) + " keep " + number(kept) + " remove " + number(removals))
    return 0
end fn

fn main() -> i32
    let usage = "usage: covenant-plan verify FILE | plan OLD_OR_DASH NEW | rollback CURRENT OLD\n"
    if arg_count() == 2 and arg(0) == "verify" then
        let parsed = read_generation(arg(1))
        if parsed.is_error() then return refuse(parsed.unwrap_error()) end if
        let checked = parsed.unwrap()
        println("verified " + checked.environment + " " + checked.channel + " " + checked.platform +
            " sequence " + number(checked.sequence) + " packages " + number(checked.rows.len()))
        return 0
    end if
    if arg_count() != 3 or (arg(0) != "plan" and arg(0) != "rollback") then
        write_error(usage)
        return 2
    end if
    let candidate = read_generation(arg(2))
    if candidate.is_error() then return refuse(candidate.unwrap_error()) end if
    let wanted = candidate.unwrap()
    if arg(1) == "-" then
        if arg(0) != "plan" then return refuse("rollback requires an installed generation") end if
        let empty: array<package_row> = []
        let initial = generation { environment: wanted.environment, channel: wanted.channel,
            platform: wanted.platform, sequence: 0, rows: empty }
        return transition(initial, wanted, false)
    end if
    let installed = read_generation(arg(1))
    if installed.is_error() then return refuse(installed.unwrap_error()) end if
    return transition(installed.unwrap(), wanted, arg(0) == "rollback")
end fn
