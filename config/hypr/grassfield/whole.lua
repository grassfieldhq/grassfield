-- Hyprland 0.57 stops a configuration that takes more than 1.5 s to read and goes on with what it read: on a computer that starts slowly
-- (a cold disk, a loaded machine) the bindings, which come late, were left out, and the session began without one shortcut, under a red bar
-- (seen on the test machine, 2026-12-26). The second reading finds every file in memory and takes a few milliseconds, so it is asked for
-- once more, twice at most per session: a module that fails for another reason fails again and keeps its error on screen.
--
-- Loaded first by session.lua. The handler runs once the reading has ended, within a time of its own.

local M = {}

M.MODULES = { "core", "bindings", "forwarding", "autostart", "system" }
M.TRIES = 2

local function count_file()
  local dir, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
  if not dir or dir == "" or not instance or not instance:match("^[%w_%-]+$") then return nil end
  return dir .. "/hypr/" .. instance .. "/grassfield-config-tries"
end

-- Hyprland's own `require` reports a module that failed and leaves an empty table in its place (0.57, safeLuaRequire).
function M.missing()
  local out = {}
  for _, name in ipairs(M.MODULES) do
    local loaded = package.loaded["grassfield." .. name]
    if not loaded or (type(loaded) == "table" and next(loaded) == nil) then out[#out + 1] = name end
  end
  return out
end

function M.check()
  local missing = M.missing()
  if #missing == 0 then return false end
  local path = count_file()
  if not path then return false end
  local f = io.open(path, "r")
  local tries = f and tonumber(f:read("l")) or 0
  if f then f:close() end
  if tries >= M.TRIES then return false end
  f = io.open(path, "w")
  if not f then return false end
  f:write(tostring(tries + 1), "\n")
  f:close()
  print("grassfield: the configuration was not read to its end (" .. table.concat(missing, ", ") .. " missing): reading it again")
  -- At the session's start Hyprland answers only once it is up.
  hl.exec_cmd("for k in $(seq 60); do sleep 1; hyprctl reload >/dev/null 2>&1 && break; done")
  return true
end

hl.on("config.reloaded", function() pcall(M.check) end)

return M
