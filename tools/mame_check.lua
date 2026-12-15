-- mame_check.lua: run pokeyreset in MAME, save its screens and data, then exit.
-- See tools/mame_check.sh. Reads the program's own memory; presses the console keys, a
-- keyboard key and RESET. In "reset" mode it also writes a marker into the UI state byte
-- (which only this script reads) to see the program re-enter its title.
--   PRT_OUT   folder for sweep.txt, code*.txt, bz.txt, minutes.txt and timing.txt
--             (snapshots go to -snapshot_directory; timing.txt says which is which)
--   PRT_LBL   build/pokeyreset.lbl
--   PRT_MODE  verdict  title, scan, verdict, raw data page
--             full     as verdict, plus: START, SELECT, OPTION and SPACE pressed during the scan
--                      must change nothing; SELECT and OPTION during the deep scan must not stop
--                      it; after the whole deep scan the sweep data must be byte for byte as it
--                      was; the combined screen and the three pages after it
--             stop     verdict, then the deep scan stopped with START after STOP_AT trials: the
--                      combined screen must say INCOMPLETE
--             reset    RESET on the verdict, on the title, during the scan, on the raw data page
--                      and during the deep scan: each time the program must come back to its
--                      title and run the scan again
--   PRT_HOLD  frames on the verdict screen before its snapshot (default 300)
--   PRT_EXTRA more verdict snapshots, at these frame counts (for example "120,190")
--   STOP_AT   deep scan trials before START in "stop" mode (default 200000)
--   PRT_SIM   TEST ONLY (SIMULATED: not MAME's POKEY and not a chip): during the scan, every
--             RANDOM read returns what a chip with this fixed offset would give: in the sweep
--             rnd(clock + offset) from MAME's 17-bit poly (pokeymodel.py rnd); in the 9-bit
--             check MAME's 9-bit poly stepped once per CPU cycle of emulated time since the
--             AUDCTL write (so any gap between reads is simulated too). For checking the program's own
--             analysis paths (MATCH, the timing check, the 9-bit check) in MAME.
--   PRT_SIM_SPLIT  with PRT_SIM: "A-B:s" adds s to the offset for clocks A-B (a timing error)
--   PRT_SIM_9      with PRT_SIM: "fail" makes the 9-bit reads miss the pattern
local out = os.getenv("PRT_OUT") or "."
local mode = os.getenv("PRT_MODE") or "full"
local hold_v = tonumber(os.getenv("PRT_HOLD") or "300")
local stop_at = tonumber(os.getenv("STOP_AT") or "200000")
local extra = {}
for n in (os.getenv("PRT_EXTRA") or ""):gmatch("%d+") do extra[tonumber(n)] = true end
local cpu = manager.machine.devices[":maincpu"]
local mem = cpu.spaces["program"]
local function rd(a) return mem:read_u8(a) end
local sim = tonumber(os.getenv("PRT_SIM") or "")
local function now() return manager.machine.time:as_double() end

local A = {}
for ln in io.lines(os.getenv("PRT_LBL")) do
  local a, n = ln:match("al%s+(%x+)%s+%.(%S+)")
  if a then A[n] = tonumber(a, 16) end
end
-- zero page (src/pokeyreset.s, src/zp.inc)
local UISTATE, TR, NENT, VERDICT, DEEP, PAGE, MINUTE = 0x3E, 0x9D, 0xA5, 0x58, 0xE9, 0xC2, 0x38
local CLASS, BESTD, BESTM, VARIED, DANGER, ISPAL, ISXL = 0xAF, 0xAB, 0xAC, 0xAE, 0xC0, 0x9B, 0x9C
local SI, DFULL, WOBBLE, LAGN = 0x8A, 0xFA, 0x3D, 0xC6

local keys, kbd, rst = {}, nil, nil
local rst_to = nil            -- RESET pending: the address to send the CPU to
for tag, port in pairs(manager.machine.ioport.ports) do
  for name, f in pairs(port.fields) do
    for _, k in ipairs({"Start", "Select", "Option"}) do
      if name:match(k .. "$") then keys[k] = f end
    end
    if name:match("Reset") then rst = f end
    if not kbd and name:match("^Space") then kbd = f end
  end
end

-- PRT_SIM (test only): a simulated chip's RANDOM during the scan (UISTATE 2)
if sim then
  local P17, P9 = {}, {}
  local l = 0x1FFFF
  for i = 0, 0x1FFFE do
    local in8 = ((l >> 8) ~ (l >> 13)) & 1
    local in0 = l & 1
    l = l >> 1
    l = (l & 0xFF7F) | (in8 << 7)
    l = (in0 << 16) | l
    P17[i] = (l >> 8) & 0xFF
  end
  l = 0x1FF
  for i = 0, 510 do
    local x = (l & 1) ~ ((l >> 5) & 1)
    l = (l >> 1) | (x << 8)
    P9[i] = l & 0xFF
  end
  local sa, sb, ss = (os.getenv("PRT_SIM_SPLIT") or ""):match("(%d+)-(%d+):(-?%d+)")
  sa, sb, ss = tonumber(sa), tonumber(sb), tonumber(ss)
  local fail9 = os.getenv("PRT_SIM_9") == "fail"
  local nine_on, n9, t9 = false, 0, 0
  SIM_W = mem:install_write_tap(0xD208, 0xD208, "sim_audctl", function(o, d)
    nine_on = (d & 0x80) ~= 0; n9 = 0; t9 = now()
    return d
  end)
  SIM_R = mem:install_read_tap(0xD20A, 0xD20A, "sim_random", function(o, d)
    if rd(UISTATE) ~= 2 then return d end
    if nine_on then
      n9 = n9 + 1
      if fail9 then return (n9 * 37) & 0xFF end
      local clk = rd(ISPAL) ~= 0 and 1773447 or 1789772.5      -- CPU clock, PAL or NTSC
      return P9[(100 + math.floor((now() - t9) * clk + 0.5)) % 511]
    end
    local k = 20 + rd(SI)
    local off = sim
    if sa and k >= sa and k <= sb then off = off + ss end
    return P17[(k + off) % 0x1FFFF]
  end)
end

local tl = io.open(out .. "/timing.txt", "w")
local function log(s) tl:write(string.format("%10.3f %s\n", now(), s)); tl:flush() end
log("start, mode " .. mode .. (sim and ("; SIMULATED CHIP (test only): offset " .. sim ..
    " split " .. (os.getenv("PRT_SIM_SPLIT") or "none") .. " 9-bit " .. (os.getenv("PRT_SIM_9") or "ok")) or "") ..
    "; keys found: " .. (keys.Start and "Start " or "") ..
    (keys.Select and "Select " or "") .. (keys.Option and "Option " or "") ..
    (kbd and "Space " or "") .. (rst and ("reset key '" .. rst.name .. "'") or "no reset key"))

local function code_now()
  local n = rd(A.codelen)
  local code = ""
  for i = 0, n - 1 do code = code .. string.char(rd(A.codebuf + i)) end
  return code
end

local function dump(name)
  local f = io.open(out .. "/sweep.txt", "w")
  f:write("# pokeyreset sweep v1 (from MAME memory): clock main n alt altn others\n")
  for i = 0, 240 do
    f:write(string.format("%d %02X %d %02X %d %d\n", 20 + i, rd(A.sv1 + i), rd(A.sn1 + i),
      rd(A.sv2 + i), rd(A.sn2 + i), rd(A.snx + i)))
  end
  f:close()
  local c = io.open(out .. "/" .. name, "w")
  local bd = rd(BESTD); if bd > 127 then bd = bd - 256 end
  c:write(string.format("code %s\nverdict %d class %d bestd %d bestm %d varied %d danger %d pal %d xl %d wobble %d tcheck %d tgrp %d toff %d nine %d\n",
    code_now(), rd(VERDICT), rd(CLASS), bd, rd(BESTM), rd(VARIED), rd(DANGER), rd(ISPAL), rd(ISXL), rd(WOBBLE),
    rd(A.tcheck), rd(A.tgrp), rd(A.toff), rd(A.nine)))
  c:close()
  log(name .. ": code " .. code_now())
end

-- the quick scan's results: the 5 sweep tables, the analysis results in zero page ($AA-$C0),
-- the verdict, the wobble flag and the lag count
local function sweep_bytes()
  local t = {}
  for _, base in ipairs({A.sv1, A.sn1, A.sv2, A.sn2, A.snx}) do
    for i = 0, 240 do t[#t + 1] = rd(base + i) end
  end
  for a = 0xAA, 0xC0 do                      -- not $B1-$B2: crc, the CRC routine's work register
    if a ~= 0xB1 and a ~= 0xB2 then t[#t + 1] = rd(a) end
  end
  t[#t + 1] = rd(VERDICT); t[#t + 1] = rd(WOBBLE); t[#t + 1] = rd(LAGN)
  return t
end
local saved

local function trials()
  return rd(TR) + 256 * rd(TR + 1) + 65536 * rd(TR + 2) + 16777216 * rd(TR + 3)
end

local function dump_bz()
  local b = io.open(out .. "/bz.txt", "w")
  b:write(string.format("trials %d complete %d\n", trials(), rd(DFULL)))
  for i = 0, rd(NENT) - 1 do
    local n = rd(A.e_n0 + i) + 256 * rd(A.e_n1 + i) + 65536 * rd(A.e_n2 + i) + 16777216 * rd(A.e_n3 + i)
    b:write(string.format("%02X %02X %02X %d %d\n", rd(A.e_r1 + i), rd(A.e_r2 + i), rd(A.e_r3 + i),
      rd(A.e_c + i) == 1 and 219 or 221, n))
  end
  b:close()
end

local function dump_minutes()      -- the triples are sorted by the time the combined screen shows
  local m = io.open(out .. "/minutes.txt", "w")
  local n = math.min(rd(NENT), 16)
  local head = "# minute trials"
  for i = 0, n - 1 do
    head = head .. string.format(" %02X.%02X.%02X/%d", rd(A.e_r1 + i), rd(A.e_r2 + i), rd(A.e_r3 + i),
      rd(A.e_c + i) == 1 and 219 or 221)
  end
  m:write(head .. "\n")
  for mi = 0, rd(MINUTE) do
    local line = string.format("%d %d", mi + 1, rd(A.mtr0 + mi) + 256 * rd(A.mtr1 + mi) + 65536 * rd(A.mtr2 + mi))
    for i = 0, n - 1 do
      local k = mi * 16 + rd(A.e_id + i)
      line = line .. " " .. (rd(A.e_m0 + k) + 256 * rd(A.e_m1 + k) + 65536 * rd(A.e_m2 + k))
    end
    m:write(line .. "\n")
  end
  m:close()
end

-- a script of steps; each runs once a frame until it returns true
local step, t, pressed, hold = 1, 0, nil, 8
local fails = 0
local function press(k, frames)
  local f = (k == "Space" and kbd) or (k == "Reset" and rst) or keys[k]
  if f then f:set_value(1); pressed = f; hold = frames or 8
  elseif k == "Reset" then
    -- MAME has no System Reset input for these machines (and soft_reset restarts this script),
    -- so do what the key does: on an XL/XE a 6502 reset (through the $FFFC vector); on a
    -- 400/800 the OS warm start that its reset NMI leads to (WARMSV, $E474). The jump is made
    -- from a debugger breakpoint, at an instruction boundary (writing PC between frames is not
    -- safe on this CPU core); the frame callback re-arms it until it fires.
    local xl = rd(ISXL) == 1
    rst_to = xl and (rd(0xFFFC) + 256 * rd(0xFFFD)) or 0xE474
    log(string.format("RESET as the key does it: %s, PC=$%04X", xl and "6502 reset vector" or "OS warm start", rst_to))
  end
end
local function snap(what) manager.machine.video:snapshot(); log("snapshot " .. what) end
local function check(ok, what)
  log((ok and "PASS " or "FAIL ") .. what)
  if not ok then fails = fails + 1 end
end
local function wait_state(s, frames, f)   -- s for `frames` frames in a row, then f
  return function()
    if rd(UISTATE) == s then t = t + 1 else t = 0 end
    if t == frames then t = 0; f(); return true end
  end
end
local function wait_page(p, frames, f)
  return function()
    if rd(UISTATE) == 4 and rd(PAGE) == p then t = t + 1 else t = 0 end
    if t == frames then t = 0; f(); return true end
  end
end

local S = {}
local function add(f) S[#S + 1] = f end
local scan_t0

-- title, scan, verdict (all modes)
add(wait_state(1, 150, function() snap("title") end))
add(function()
  if rd(UISTATE) == 2 then log("scan starts"); scan_t0 = now(); t = 0; return true end
end)
if mode == "full" then
  for _, k in ipairs({"Start", "Select", "Option", "Space", "Start"}) do
    add(function()
      t = t + 1
      if t == 60 then t = 0; press(k, 20); log("pressed " .. k .. " during the scan, at sweep clock " .. (20 + rd(SI))); return true end
    end)
  end
  add(function()
    local u = rd(UISTATE)
    if u ~= 2 and u ~= 3 then check(false, "keys during the scan: left the scan (state " .. u .. ")"); return true end
    if u == 3 then
      check(rd(SI) == 241, string.format("keys during the scan changed nothing: all 241 clocks swept, %.1f s", now() - scan_t0))
      t = 0; return true
    end
  end)
end
add(function()
  if rd(UISTATE) == 3 then log("verdict " .. rd(VERDICT)); dump("code.txt"); saved = sweep_bytes(); t = 0; return true end
end)
add(function()
  t = t + 1
  if extra[t] then snap("verdict at frame " .. t) end
  if t == hold_v then snap("verdict"); t = 0; return true end
end)

if mode == "verdict" or mode == "full" then
  add(function() press("Select"); t = 0; return true end)
  add(wait_page(1, 60, function() snap("raw data") end))
  add(function() press("Select"); t = 0; return true end)
end

if mode == "full" then
  add(wait_state(3, 30, function() press("Start"); log("deep scan") end))
  add(function()
    if rd(UISTATE) == 5 then t = t + 1 end
    if t == 3000 then press("Select", 20); log("pressed Select during the deep scan at " .. trials() .. " trials"); t = 0; return true end
  end)
  add(function()
    t = t + 1
    if t == 200 then press("Option", 20); log("pressed Option during the deep scan"); t = 0; return true end
  end)
  add(function()
    t = t + 1
    if t == 200 then check(rd(UISTATE) == 5, "SELECT and OPTION during the deep scan: still scanning"); t = 0; return true end
  end)
  add(wait_state(3, 400, function()
    log("combined screen"); dump_bz(); dump_minutes()
    check(rd(DEEP) == 1 and rd(DFULL) == 1 and trials() == 1048576, "deep scan complete: 1,048,576 trials")
    local now_b, same = sweep_bytes(), true
    for i = 1, #saved do if saved[i] ~= now_b[i] then same = false; log("  differs at byte " .. i); break end end
    check(same, "sweep data identical before and after the deep scan (" .. #saved .. " bytes)")
    local c = io.open(out .. "/code2.txt", "w"); c:write("code " .. code_now() .. "\n"); c:close()
    log("combined code " .. code_now())
    snap("combined screen")
  end))
  add(function() press("Select"); t = 0; return true end)
  add(wait_page(1, 60, function() snap("raw data after the deep scan") end))
  add(function() press("Select"); t = 0; return true end)
  add(wait_page(2, 60, function() snap("deep scan totals") end))
  add(function() press("Select"); t = 0; return true end)
  add(wait_page(3, 60, function() snap("minute by minute") end))
  add(function() press("Select"); t = 0; return true end)
  add(wait_state(3, 60, function() check(rd(DEEP) == 1, "SELECT: back to the combined screen") end))
end

if mode == "stop" then
  add(wait_state(3, 30, function() press("Start"); log("deep scan") end))
  add(function()
    if rd(UISTATE) == 5 and trials() >= stop_at then
      press("Start", 20); log("pressed START at " .. trials() .. " trials"); t = 0; return true
    end
  end)
  add(wait_state(3, 400, function()
    dump_bz()
    check(rd(DFULL) == 0 and trials() < 1048576, "START stopped the deep scan early: " .. trials() .. " trials, marked incomplete")
    local c = io.open(out .. "/code2.txt", "w"); c:write("code " .. code_now() .. "\ntrials " .. trials() .. "\n"); c:close()
    log("combined code " .. code_now())
    snap("combined screen, incomplete")
  end))
  add(function() press("Select"); t = 0; return true end)
  add(wait_page(1, 30, function() press("Select") end))
  add(wait_page(2, 60, function() snap("deep scan totals, incomplete") end))
end

if mode == "reset" then
  local function reset_then(stage)
    add(function()
      mem:write_u8(UISTATE, 0x77)            -- a marker: the title must replace it
      press("Reset", 10); log("RESET " .. stage); t = 0; return true
    end)
    add(function()
      t = t + 1
      if rd(UISTATE) == 1 then check(true, "RESET " .. stage .. ": back to the title"); t = 0; return true end
      if t == 1500 then
        check(false, "RESET " .. stage .. ": no title in 30 s (state " .. rd(UISTATE) .. ")")
        snap("after RESET " .. stage); t = 0; return true
      end
    end)
  end
  reset_then("on the verdict screen")
  add(wait_state(1, 100, function() snap("title after RESET") end))
  reset_then("on the title")
  add(function() if rd(UISTATE) == 2 then t = t + 1 end; if t == 200 then t = 0; return true end end)
  reset_then("during the scan")
  add(wait_state(3, 60, function() press("Select") end))
  add(wait_page(1, 60, function() end))
  reset_then("on the raw data page")
  add(wait_state(3, 60, function() press("Start") end))
  add(wait_state(5, 300, function() end))
  reset_then("during the deep scan")
  add(wait_state(3, 100, function()
    check(rd(DEEP) == 0, "after the last RESET: the scan ran again to a fresh verdict screen")
    dump("code-after-reset.txt"); snap("verdict after RESET")
  end))
end

add(function()
  log(fails == 0 and "ALL CHECKS PASSED" or (fails .. " CHECKS FAILED"))
  tl:close(); manager.machine:exit(); return true
end)

local release_in = 0
emu.register_frame_done(function()
  if rst_to then
    local pc = cpu.state["PC"].value
    if rd(UISTATE) == 0x77 then             -- the OS has not cleared the marker yet
      if pc < 0xC000 then                     -- still in the program: a breakpoint where it is now
        manager.machine.debugger:command(string.format(
          "bpset %x,1,{do b@3e=0; do pc=%x; do sp=1ff; do p=p|4; bpclear; g}", pc, rst_to))
      end                                     -- (in the OS ROM: taken, or an interrupt; wait)
      return
    end
    rst_to = nil
  end
  if pressed then
    release_in = release_in + 1
    if release_in == hold then pressed:clear_value(); pressed = nil; release_in = 0 end
    return
  end
  if S[step] and S[step]() then step = step + 1 end
end)
