; zp.inc: zero page and constants of the presentation code (ui.s, gfx.s, sound.s)

; ---------------------------------------------------------------- zero page (presentation)
bptr    = $40           ; 2: bitmap pointer
lx0     = $42
ly0     = $43
lx1     = $44
ly1     = $45
ldxa    = $46
ldya    = $47
lerr    = $48
pmask   = $49
ystl    = $4A
ysth    = $4B
bufhi   = $4C           ; high byte of the hidden band buffer
front   = $4D           ; band shown: 0 = A, 1 = B
flipreq = $4E           ; 1 = show the hidden buffer at the next vertical blank
frame   = $4F
t50     = $50           ; 2: 1/50 s ticks (PAL and NTSC)
dlirow  = $52
frm6    = $53
huec    = $54           ; screen hue (lum 0 = background)
hue_now = $55
hdc     = $56           ; headline colour
canim   = $57           ; 1 = MATCH effects
verdict = $58
dlp     = $59           ; 2: display list for the VBI to set
dmac    = $5B
blms    = $5C           ; 2: address of the band's LMS high byte in DL_V
gi      = $5E
gj      = $5F
prevk   = $E1
xstate  = $E2           ; explosion frame, 0 = none
eptr    = $E3           ; 2
eptr2   = $E5           ; 2
hrows   = $E7
vsound  = $E8           ; 1 = play the verdict's sound when the screen opens
deep_done = $E9
t0      = $EA           ; 2
gk      = $EC
gv      = $ED
gn      = $EE
hud     = $EF
cbuf    = $F0           ; 10: result code bits (80)
dfull   = $FA           ; 1 = the deep scan ran all 1,048,576 trials
ck0     = $CE
ck1     = $CF
bl_y    = $FB
bl_i    = $FC
bl_r    = $FD
bl_v    = $FE
boomed  = $FF
minute  = $38           ; deep scan: minute 0-15 (by video frames)
mbase   = $39           ; minute * 16
fcnt    = $3A           ; 2: frames in this minute
lastvc  = $3C
wobble  = $3D           ; 1 = ask for the deep scan on the verdict screen
uistate = $3E           ; for tools/mame_check.lua: 1 title, 2 scan, 3 verdict, 4 text page, 5 deep scan
mirror  = $3F           ; 1 = draw the tank mirrored (gfx.s)

V_INNOCENT = 0
V_MATCH    = 1
V_RARE     = 2
V_EMU      = 3

HUE_GREEN  = $C0
HUE_RED    = $30

; music zero page: per-voice values at X = 0, 2, 4 (LEAD, HARM, BASS)
m_ptr   = $60           ; 6: stream pointers (used as (m_ptr, x))
m_tim   = $66           ; 6: ticks left in the current note
m_note  = $6C           ; 6: current note
m_pos   = $72           ; 6: ticks since the note started
m_dur   = $78           ; 6: note length
m_on    = $7E           ; voices still playing
sfx     = $7F           ; 0 none, 1 siren, 2 explosion, 3 pause before the tune
sfxt    = $D4           ; ticks in the current effect
sirn    = $D5           ; 2: siren divider
m_arp   = $D7           ; arpeggio step 0-2
f16lp   = $D8           ; 2: pitch tables for this machine (PAL or NTSC)
f16hp   = $DA           ; 2
f8p     = $DC           ; 2
mt      = $DE
mt2     = $DF
ps_t    = $E0

