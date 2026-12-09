-- mame_check.lua: run pokeyreset in MAME, save its screens and data, then exit.
-- See tools/mame_check.sh. Reads only the program's own memory; presses the console keys.
--   PRT_OUT   folder for sweep.txt, bz.txt, code.txt and timing.txt (snapshots: -snapshot_directory)
--   PRT_LBL   build/pokeyreset.lbl
--   PRT_MODE  "full" (title, verdict, raw data, deep scan, results) or "verdict" (stop after the
--             raw data page)
--   PRT_HOLD  frames to wait on the verdict screen before its snapshot (default 300)
--   PRT_EXTRA more verdict snapshots, at these frame counts (for example "120,190")
local out = os.getenv("PRT_OUT") or "."
local mode = os.getenv("PRT_MODE") or "full"
local hold_v = tonumber(os.getenv("PRT_HOLD") or "300")
local extra = {}                -- PRT_EXTRA: more verdict snapshots, at these frame counts
for n in (os.getenv("PRT_EXTRA") or ""):gmatch("%d+") do extra[tonumber(n)] = true end
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local function rd(a) return mem:read_u8(a) end
local function now() return manager.machine.time:as_double() end

local A = {}
for ln in io.lines(os.getenv("PRT_LBL")) do
  local a, n = ln:match("al%s+(%x+)%s+%.(%S+)")
  if a then A[n] = tonumber(a, 16) end
end
-- zero page (src/pokeyreset.s, src/zp.inc)
local UISTATE, TR, NENT, VERDICT, DEEP = 0x3E, 0x9D, 0xA5, 0x58, 0xE9
local CLASS, BESTD, BESTM, VARIED, DANGER, ISPAL, ISXL = 0xAF, 0xAB, 0xAC, 0xAE, 0xC0, 0x9B, 0x9C

local keys = {}
for _, port in pairs(manager.machine.ioport.ports) do
  for name, f in pairs(port.fields) do
    for _, k in ipairs({"Start", "Select", "Option"}) do
      if name:match(k .. "$") then keys[k] = f end
    end
  end
end

local tl = io.open(out .. "/timing.txt", "w")
local function log(s) tl:write(string.format("%10.3f %s\n", now(), s)); tl:flush() end
log("start; keys found: " .. (keys.Start and "Start " or "") .. (keys.Select and "Select " or "") ..
    (keys.Option and "Option" or ""))

local function dump()
  local f = io.open(out .. "/sweep.txt", "w")
  f:write("# pokeyreset sweep v1 (from MAME memory): clock main n alt altn others\n")
  for i = 0, 240 do
    f:write(string.format("%d %02X %d %02X %d %d\n", 20 + i, rd(A.sv1 + i), rd(A.sn1 + i),
      rd(A.sv2 + i), rd(A.sn2 + i), rd(A.snx + i)))
  end
  f:close()
  local c = io.open(out .. "/code.txt", "w")
  local code = ""
  for i = 0, 13 do code = code .. string.char(rd(A.codebuf + i)) end
  local bd = rd(BESTD); if bd > 127 then bd = bd - 256 end
  c:write(string.format("code %s\nverdict %d class %d bestd %d bestm %d varied %d danger %d pal %d xl %d\n",
    code, rd(VERDICT), rd(CLASS), bd, rd(BESTM), rd(VARIED), rd(DANGER), rd(ISPAL), rd(ISXL)))
  c:close()
  log("code " .. code)
end

local function dump_bz()
  local b = io.open(out .. "/bz.txt", "w")
  local tr = rd(TR) + 256 * rd(TR + 1) + 65536 * rd(TR + 2) + 16777216 * rd(TR + 3)
  b:write(string.format("trials %d\n", tr))
  for i = 0, rd(NENT) - 1 do
    local n = rd(A.e_n0 + i) + 256 * rd(A.e_n1 + i) + 65536 * rd(A.e_n2 + i) + 16777216 * rd(A.e_n3 + i)
    b:write(string.format("%02X %02X %02X %d %d\n", rd(A.e_r1 + i), rd(A.e_r2 + i), rd(A.e_r3 + i),
      rd(A.e_c + i) == 1 and 219 or 221, n))
  end
  b:close()
end

-- a script of steps; each waits for a condition, then acts
local step, t, pressed = 1, 0, nil
local function press(k) if keys[k] then keys[k]:set_value(1); pressed = k end end
local function snap(what) manager.machine.video:snapshot(); log("snapshot " .. what) end
local steps = {
  function() if rd(UISTATE) == 1 then t = t + 1 end; if t == 150 then snap("title"); return true end end,
  function() if rd(UISTATE) == 2 then log("scan starts"); t = 0; return true end end,
  function() if rd(UISTATE) == 3 then log("verdict " .. rd(VERDICT)); dump(); t = 0; return true end end,
  function()
    t = t + 1
    if extra[t] then snap("verdict at frame " .. t) end
    if t == hold_v then snap("verdict"); press("Select"); t = 0; return true end
  end,
  function() if rd(UISTATE) == 4 then t = t + 1 end; if t == 60 then snap("raw data"); return true end end,
  function()
    if mode ~= "full" then return true end
    press("Select"); t = 0; return true
  end,
  function()
    if mode ~= "full" then return true end
    if rd(UISTATE) == 3 then t = t + 1 end
    if t == 30 then press("Start"); log("deep scan"); return true end
  end,
  function()
    if mode ~= "full" then return true end
    if rd(UISTATE) == 4 and rd(DEEP) == 1 then t = t + 1 end
    if t == 60 then log("deep scan results"); dump_bz(); snap("deep scan results"); return true end
  end,
  function() tl:close(); manager.machine:exit(); return true end,
}

local release_in = 0
emu.register_frame_done(function()
  if pressed then
    release_in = release_in + 1
    if release_in == 8 then keys[pressed]:clear_value(); pressed = nil; release_in = 0 end
    return
  end
  if steps[step] and steps[step]() then step = step + 1 end
end)
