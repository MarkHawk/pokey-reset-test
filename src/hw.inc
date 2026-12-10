; hw.inc: Atari 8-bit hardware registers used by pokeyreset (names as in the Atari manuals)

; GTIA
GRAFP0  = $D00D
GRAFP1  = $D00E
GRAFP2  = $D00F
GRAFP3  = $D010
GRAFM   = $D011
PAL     = $D014         ; read: bits 1-3 clear on PAL machines, set on NTSC
COLPF0  = $D016
COLPF1  = $D017
COLPF2  = $D018
COLBK   = $D01A
PRIOR   = $D01B
GRACTL  = $D01D
BOOTQ   = $09           ; OS: BOOT? (bit 0: disk boot done, so warm start calls DOSINI)
DOSINI  = $0C           ; OS: called on every warm start (RESET)
COLDST  = $0244         ; OS: 0 = RESET is a warm start
CONSOL  = $D01F         ; read: bit 0 START, 1 SELECT, 2 OPTION (0 = pressed)

; POKEY
AUDF1   = $D200
AUDC1   = $D201
AUDF2   = $D202
AUDC2   = $D203
AUDF3   = $D204
AUDC3   = $D205
AUDF4   = $D206
AUDC4   = $D207
AUDCTL  = $D208
RANDOM  = $D20A
IRQEN   = $D20E
SKCTL   = $D20F

; PIA
PORTB   = $D301
PBCTL   = $D303

; ANTIC
DMACTL  = $D400
CHACTL  = $D401
DLISTL  = $D402
DLISTH  = $D403
CHBASE  = $D409
WSYNC   = $D40A
VCOUNT  = $D40B
NMIEN   = $D40E
