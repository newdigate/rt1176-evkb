# evkb.cmake — one-line bootstrap for every example: include AFTER project().
#
#   include(${CMAKE_CURRENT_LIST_DIR}/../../../evkb.cmake)
#
# It (1) pulls in teensy-cmake-macros (a ${TEENSY_LIB_ROOT}/teensy-cmake-macros
# checkout if present, else GitHub at the pinned ref), (2) declares the pinned
# library manifest behind import_evkb_library()/evkb_library_dir(), (3) imports
# the board's core and points COREPATH at wherever it resolved to.
#
# Local-first: a developer's ${TEENSY_LIB_ROOT}/<lib> checkout always wins
# (working tree, uncommitted edits included) — TEENSY_LIB_ROOT defaults to
# ~/Development (env var to override). A fresh clone with no sibling checkouts
# fetches everything from GitHub at the pinned refs below. Set the
# CPM_SOURCE_CACHE env var (e.g. ~/.cache/CPM) to clone each repo once across
# all build dirs — covers every declared library INCLUDING the core; the one
# exception is teensy-cmake-macros itself, fetched with plain FetchContent
# (~½ MB; deliberately not CPM, so the single CPM pin stays in the macros —
# see docs/superpowers/specs/2026-08-14-shared-cores-macros-resolution-design.md).
#
# -DEVKB_FORCE_FETCH=ON ignores every local checkout — the "fresh user"
# simulation used to test this file.
#
# Updating a pin: push the library, paste its new SHA here, commit.

if(DEFINED EVKB_CMAKE_INCLUDED)
    return()
endif()
set(EVKB_CMAKE_INCLUDED 1)

set(EVKB_ROOT ${CMAKE_CURRENT_LIST_DIR})
option(EVKB_FORCE_FETCH "Ignore local sibling checkouts; fetch at the pinned refs" OFF)

# --- board axis (before the macros: the COREPATH pre-set needs the subdir) ---
# Which board this build targets. Drives the core subdir below and the QEMU
# machine in tools/gate-lib.sh. Default rt1176 so every existing example
# builds exactly as before without being edited.
set(EVKB_BOARD "rt1176" CACHE STRING "Target board: rt1176 (MIMXRT1170-EVKB), rt1062 (MIMXRT1060-EVKB) or nosh (Nosh RT1176 board)")
set_property(CACHE EVKB_BOARD PROPERTY STRINGS rt1176 rt1062 nosh)
# nosh is the same RT1176 silicon and the same core directory as rt1176; what
# differs is the board (SDRAM 128 MB @ 132 MHz, microSD on USDHC2, no Ethernet,
# the Nosh pin table) and the macros select that with TEENSY_BOARD=NOSH
# (-DARDUINO_NOSH, imxrt1176_nosh.ld) -- TEENSY_VERSION stays 117. The toolchain
# file owns TEENSY_BOARD, exactly as it owns TEENSY_VERSION; we only check it.
if(EVKB_BOARD STREQUAL "rt1176")
    set(EVKB_CORE_SUBDIR imxrt1176)
    set(_evkb_expected_tv 117)
    set(_evkb_expected_tb MIMXRT1170_EVKB)
    set(_evkb_toolchain rt1170-evkb.toolchain.cmake)
elseif(EVKB_BOARD STREQUAL "rt1062")
    set(EVKB_CORE_SUBDIR teensy4)
    set(_evkb_expected_tv 42)
    set(_evkb_expected_tb TEENSY41)   # the macros' own name for the 42 build; no toolchain sets it
    set(_evkb_toolchain rt1062-evkb.toolchain.cmake)
elseif(EVKB_BOARD STREQUAL "nosh")
    set(EVKB_CORE_SUBDIR imxrt1176)
    set(_evkb_expected_tv 117)
    set(_evkb_expected_tb NOSH)
    set(_evkb_toolchain nosh.toolchain.cmake)
else()
    message(FATAL_ERROR "EVKB_BOARD must be rt1176, rt1062 or nosh, got '${EVKB_BOARD}'")
endif()
# The toolchain file supplies TEENSY_VERSION; the board flag and the toolchain
# must agree. A mismatch used to configure CLEAN and die deep in the core
# compile — wrong -D__IMXRT1176__, a linker script that does not exist in the
# selected core (e.g. teensy4/imxrt1176.ld) — looking like a board or model
# problem rather than a build misconfiguration. Name it at configure time.
if(NOT DEFINED TEENSY_VERSION OR NOT TEENSY_VERSION EQUAL _evkb_expected_tv)
    message(FATAL_ERROR "EVKB_BOARD=${EVKB_BOARD} requires TEENSY_VERSION ${_evkb_expected_tv} "
        "(rt1176 -> 117 via ../../../toolchain/rt1170-evkb.toolchain.cmake, "
        "rt1062 -> 42 via ../../../toolchain/rt1062-evkb.toolchain.cmake, "
        "nosh -> 117 via ../../../toolchain/nosh.toolchain.cmake); got '${TEENSY_VERSION}'")
endif()
# Same check for the board within the 117 family. rt1176 accepts an unset
# TEENSY_BOARD (the macros default it to MIMXRT1170_EVKB); nosh needs it set,
# which is what nosh.toolchain.cmake does. Without this, EVKB_BOARD=nosh with
# the rt1170 toolchain would silently build and gate an EVKB image under a
# `nosh:` gate id -- a vacuous pass of exactly the kind this tree hunts.
if(_evkb_expected_tv EQUAL 117)
    if(DEFINED TEENSY_BOARD AND NOT TEENSY_BOARD STREQUAL "" AND NOT TEENSY_BOARD STREQUAL _evkb_expected_tb)
        message(FATAL_ERROR "EVKB_BOARD=${EVKB_BOARD} requires TEENSY_BOARD ${_evkb_expected_tb} "
            "(use ../../../toolchain/${_evkb_toolchain}); got '${TEENSY_BOARD}'")
    endif()
    if(EVKB_BOARD STREQUAL "nosh" AND (NOT DEFINED TEENSY_BOARD OR TEENSY_BOARD STREQUAL ""))
        message(FATAL_ERROR "EVKB_BOARD=nosh requires TEENSY_BOARD NOSH: configure with "
            "-DCMAKE_TOOLCHAIN_FILE=../../../toolchain/nosh.toolchain.cmake (not rt1170-evkb)")
    endif()
endif()

# --- TEENSY_LIB_ROOT: where sibling checkouts live ---------------------------
# Set BEFORE the macros load so both computations agree by construction.
# evkb's default wins by construction; keep in sync with the macros' own
# block (CMakeLists.include.txt, TEENSY_LIB_ROOT).
if(NOT DEFINED TEENSY_LIB_ROOT)
    if(DEFINED ENV{TEENSY_LIB_ROOT})
        set(TEENSY_LIB_ROOT "$ENV{TEENSY_LIB_ROOT}" CACHE PATH "root for sibling library checkouts")
    else()
        set(TEENSY_LIB_ROOT "$ENV{HOME}/Development" CACHE PATH "root for sibling library checkouts")
    endif()
endif()
# Map evkb's knob onto the generic flag the resolver honors. Respect a
# directly-passed -DTEENSY_FORCE_FETCH=ON too — the macros' README documents
# that flag, so it must not be silently clobbered here.
if(EVKB_FORCE_FETCH OR TEENSY_FORCE_FETCH)
    set(TEENSY_FORCE_FETCH ON)
else()
    set(TEENSY_FORCE_FETCH OFF)
endif()

# --- COREPATH pre-set: suppress the macros' own core resolution --------------
# The macros resolve teensy-cores themselves when COREPATH is undefined; evkb
# resolves the core through its own manifest (pinned below) instead. Economy,
# not safety: the real value is FORCEd after resolution, before the first
# import bakes it into link flags.
if(EXISTS "${TEENSY_LIB_ROOT}/teensy-cores/${EVKB_CORE_SUBDIR}" AND NOT EVKB_FORCE_FETCH)
    set(COREPATH "${TEENSY_LIB_ROOT}/teensy-cores/${EVKB_CORE_SUBDIR}/")
else()
    set(COREPATH "${CMAKE_BINARY_DIR}/evkb-corepath-pending/")   # placeholder; FORCEd below
endif()

# --- teensy-cmake-macros (the build system itself) ---------------------------
# Plain FetchContent, deliberately NOT CPM: the macros own the single CPM pin,
# and this bootstrap must not duplicate it (dual-pin drift — see the spec).
include(FetchContent)
if(EXISTS ${TEENSY_LIB_ROOT}/teensy-cmake-macros/CMakeLists.include.txt AND NOT EVKB_FORCE_FETCH)
    message(STATUS "teensy-cmake-macros: local ${TEENSY_LIB_ROOT}/teensy-cmake-macros")
    FetchContent_Declare(teensy_cmake_macros SOURCE_DIR ${TEENSY_LIB_ROOT}/teensy-cmake-macros)
else()
    message(STATUS "teensy-cmake-macros: fetching at the pinned ref")
    FetchContent_Declare(teensy_cmake_macros
        GIT_REPOSITORY https://github.com/newdigate/teensy-cmake-macros
        GIT_TAG        80e53f1adca565b71d2d189fd7447b0aac520f72)
    # 2026-11-18: 917062e -> 80e53f1 (TEENSY_BOARD, 231475a). The old pin had no
    # board axis: it ignored TEENSY_BOARD=NOSH and linked imxrt1176.ld with
    # -DARDUINO_MIMXRT1170_EVKB, so every EVKB_FORCE_FETCH Nosh build was silently
    # an EVKB image (EVKB SEMC timings). EVKB builds are unchanged (TEENSY_BOARD
    # defaults to MIMXRT1170_EVKB; forced-fetch rt1176 loopback build identical).
endif()
FetchContent_MakeAvailable(teensy_cmake_macros)
include(${teensy_cmake_macros_SOURCE_DIR}/CMakeLists.include.txt)

# --- pinned library manifest -------------------------------------------------
# teensy_declare_library(NAME <subdir under TEENSY_LIB_ROOT> URL REF <sub-path
# inside the fetched repo>). NAME is what examples pass to
# import_evkb_library()/evkb_library_dir() (matches the existing call sites).
teensy_declare_library(cores          teensy-cores/${EVKB_CORE_SUBDIR} https://github.com/newdigate/teensy-cores    7c93711afa6e237da79583a761fa912a18222711 ${EVKB_CORE_SUBDIR}) # 2026-11-20: imxrt1176 links the Teensy 4 assembly memcpy (memcpy-armv7m.S) instead of the newlib-nano byte loop -- with the D-cache off and buffers in SDRAM the byte loop cost one bus access per byte (Nosh: spectrum analysis of an 8 s clip 373 -> 160 ms). Changes EVERY rt1176 ELF that calls memcpy: all gate images rebuilt and swept, 169 gates pass. Also carries c992353 (2026-11-19): the Nosh boot header samples flash on internal loopback and startup re-inits to 132 MHz on GPIO_EMC_B2_18, because the EVKB loopback pad GPIO_SD_B2_05 is the microSD CMD line on Nosh -- without it SD.begin() on Nosh faults. # 2026-11-18: imxrt1176 pinMode(OUTPUT_OPENDRAIN) sets the pad ODE bit (bit 4 on GPIO_AD/DISP_B2, bit 5 on GPIO_LPSR); it was a push-pull output. Silicon-checked on Nosh. # 2026-11-18: imxrt1176 pinMode(INPUT_PULLUP / INPUT_PULLDOWN) now enables the pad pull (0x0C / 0x04); every mode used to write 0x0008 = PUE off, so both were plain inputs. INPUT/OUTPUT keep 0x0008, so no existing sketch changes behaviour; silicon-checked on Nosh spare pins. # 2026-11-17: F_BUS_ACTUAL defaults to 240 MHz and set_arm_clock_rt1176() records the BUS_CLK_ROOT branch it took (240/176/24 MHz); it was a constant 996000000 (the CORE clock) that nothing updated -- the Nosh bring-up banner printed bus=996000000. No core code reads it on the RT1176, so no gate behaviour changes. # 2026-11-16: IntervalTimer pit_clock_hz() decodes all eight BUS clock-root sources -- on the previous pin only mux 0 was known and startup.c's SYS_PLL3/2 route was taken as 24 MHz, so every IntervalTimer period and tone() ran 20x FAST ON SILICON (Nosh bench: tone(1000) = 20 kHz; the EVKB has had this since the RT1176 core existed). QEMU hid it because imxrt_ccm had the same gap; qemu2 >= e8ad606 models the real 240 MHz, and EVERY gate image that links IntervalTimer/tone (bt_tone_test, transport, acid_box, usb_audio_*, interval_timer_test, wprogram_parity_test, cm4 gates) must be rebuilt together with that QEMU or it runs 20x fast under the corrected model. # on cores MASTER since 2026-08-20 (the m2-serial2 branch was fast-forwarded into it); it carries imxrt1176 Serial2 on LPUART2, the M.2 Bluetooth HCI UART, and (BT-1, 2026-08-24) HardwareSerial addMemoryForRead/Write -- which networking/m2_hci_probe NEEDS: the 1 KB RX ring it installs is the only slack on a port with no flow control, and the example will not COMPILE against anything older. 2026-09-03: BT-3 phase-4 RXRTSE -- Serial2.attachRts() opt-in hardware RECEIVER flow control on LPUART2 (MODIR RXRTSE|RTSWATER, written with RE=0, re-applied in begin() so the 3 Mbaud rebaud does not drop it) + lpuart_rts::modir() host unit test; audio/bt_tone_test's M2_BT_RTS_FLOW build is the first consumer. Additive + DEFAULT-OFF (the RTS pad also drives the ENET PHY reset via R1866), so no other built ELF changes 2026-09-05 (NEW-36): ResetHandler enables the CM7 L1 INSTRUCTION cache (arm_icache_invalidate_all() + arm_icache_enable() after the .bss zero; startup_ccr_at_reset records the ROM's CCR -- read 0x00040200, IC=0) and imxrt1176.h gains the SCB cache-control surface + arm_icache_{enable,disable,invalidate_all}(); D-cache still OFF, no MPU. Changes EVERY rt1176 ELF's startup: every gate image rebuilt + freshness-checked by symbol, swept 128 gates (127 pass, 1 dispositioned: bt_tone_test[media] times out at its 120 s budget under concurrent load and passes alone -- the load-sensitivity class); silicon: timing/icache_bench_hw (flash calls 192->8.3 cyc/call = ITCM, Sbc 1106->187 us/frame, ITCM 125) + acid_box golden 0x1479CEE8 bit-identical + LOOPSTAT svc 24.5->0.46 us/iter. The variable is not mangled, so C++ sketches see it with no extern "C". 2026-09-09 NEW-41: imxrt1176 audioPllConfigure(loopDiv, num/1e6) records the running audio-PLL fraction + audioPllTrimPpm() (+-500 ppm run-time trim through a BOUNDED ai_write; the A2DP sink clock servo calls it from the SAI ISR). sai1_audio_pll_init writes the SAME AI registers (denominator 1e6, ratio unchanged -- i2s_audio_test STAGE_A byte-identical); Audio >= ff610a2 routes AudioOutputI2S through it. 2026-11-05: Nosh (ARDUINO_NOSH, TEENSY_BOARD NOSH) added beside the EVKB in imxrt1176/ -- imxrt1176_nosh.ld (128 MB SEMC SDRAM), SEMC_* board macros (132 MHz, MS 15, COL 2), the 29-pin NOSH_PIN_* table, USDHC2 + extra AD pad registers, enet.c empty on Nosh. EVKB builds are unchanged (board macro defaults to the EVKB); EVKB_BOARD=nosh needs this pin (gate: gpio-analog/blink nosh).
teensy_declare_library(Wire           Wire                 https://github.com/newdigate/Wire            0d80418232697d0935a3d694ed52eee9c9d7a8ff .) # 2026-11-16 lpi2c1176 NACK fix: wait_flag waits out the master's own STOP after NDF (and bus_recover waits MBF) -- on the previous pin a bus scan reported every SECOND address present (Nosh bench, LPI2C5, n=56 of 112, all odd); framework/nosh_bringup's I2C5_SCAN line is the consumer, n=0 on the board. QEMU gate output unchanged (its LPI2C model raises NDF and SDF together).
teensy_declare_library(SPI            SPI                  https://github.com/newdigate/SPI             ea956d93795224a09a94b6a97723a8aa7848000e .) # 2026-11-05: Nosh has no SPI bus (LPSPI1's pads are BT_DEV_WAKE / BACKLIGHT_CTL / WL_RST_B): under ARDUINO_NOSH the SPI object stays (SdFat's SpiDriver names it at link time) but begin()/end()/transfers touch no register or pad and read all-ones; SPIClass::busPresent() reports it. EVKB object code unchanged (nm/objdump checked); rt1176 sd_wav_play_test gate passes.
teensy_declare_library(PXP            PXP                  https://github.com/newdigate/PXP             354eda76bf3b3c4849db19666a5eab6303c51241 .) # Bumped 2026-09-18 (PXPOp::alphaOut, NEW-55).
teensy_declare_library(ILI9341_t3     ILI9341_t3           https://github.com/newdigate/ILI9341_t3      e69e657f360e997e93fc7736a23eba8b09d1a043 .)
teensy_declare_library(MipiDisplay    MipiDisplay          https://github.com/newdigate/MipiDisplay     4cdb46c1d96cd7d42c05003481644cf81a8c030f .) # panel chosen by the importer: import_evkb_library(MipiDisplay soc panels/<name>)
teensy_declare_library(TouchPanel     TouchPanel           https://github.com/newdigate/TouchPanel      d20499c707290985379cb407689eca7f2c14fd08 .) # controller chosen by the importer: import_evkb_library(TouchPanel gt911)
teensy_declare_library(Audio          Audio                https://github.com/newdigate/Audio           4ef7bb6d3a9001a6d664b50312d8b64ed4578233 .) # 2026-11-20: DJ deck -- the play_buffer player audio/dj_deck is built on; dj_deck will not BUILD against anything older. # 2026-11-18: output_i2s __IMXRT1176__ config_i2s() returns if SAI1 TX or RX is already running (the IMXRT1062 guard) -- a sketch with BOTH AudioOutputI2S and AudioInputI2S re-ran it from AudioInputI2S::begin(), the TX soft reset dropped FRDE, the output DMA never fired and no audio block moved (Nosh J8->J9 loopback: TCSR=0x90170000, AudioMemoryUsage 0). Output-only and input-only sketches unchanged (TE/RE clear on a fresh boot); silicon-checked on Nosh, loopback THD -72 dB. # 2026-11-07 Nosh audio: control_sgtl5000 gains a TwoWire* (Wire2 under ARDUINO_NOSH, Wire elsewhere, setWire() override) and, under __IMXRT1176__, declares the 512*Fs MCLK / 32*Fs SCLK ratios this library's RT1176 SAI config produces -- every nosh audio gate needs this pin (on the old one AudioControlSGTL5000 would mux GPIO_AD_08 = the USB2 ID pad as SCL and program 256*Fs). EVKB images unchanged (no EVKB sketch instantiates the SGTL5000 driver). # 2026-09-09 NEW-41: control_wm8962 real headphone volume (LOUT1/ROUT1 + VU latch) + headphoneVolume(0..127) for AVRCP absolute volume; output_i2s __IMXRT1176__ PLL bring-up now goes through the core's audioPllConfigure(30, 105600) (one implementation, trimmable) -- needs cores >= a9b0de5.
teensy_declare_library(SdFat          SdFat                https://github.com/newdigate/SdFat           5f349a0e9aba4b6a67ae440fb58989866da45555 .) # 2026-11-05: SdioTeensy selects the USDHC instance per board -- Nosh microSD on USDHC2 (GPIO_SD_B2_00..05, IRQ_USDHC2), EVKB stays on USDHC1; also fixes SDHC_VENDOR2 pointing at USDHC2 on every board. Nosh QEMU gates need `-drive if=sd,index=1` (gate_sd_drive does it).
teensy_declare_library(M2Radio        M2Radio              https://github.com/newdigate/M2Radio         5f9f669a5ed83a4a64a215385b8ae6a609336a31 .) # subdir chosen by the importer: import_evkb_library(M2Radio sdio iw416 [lwip]). W17/W18: dual-BSS RX tag + sendDataFrameBss + uAP netif + WPA2 TLVs. Supersedes the arduino line's 27c9264, which is an ANCESTOR of this SHA (checked, not assumed) -- so this pin carries the WiFiClass facade too -- m2_uap_lwip will NOT BUILD against anything older (verified: -DEVKB_FORCE_FETCH=ON against the previous pin fails on iw416NetifInitUap/PollDual/rxFramesByBss). BT-1 (2026-08-24) adds hci/ -- H4Parser/Hci/HciEvents/BtFwLoader/HciTransport/HciPump, the Bluetooth HCI transport and the NXP V3 UART firmware download; networking/m2_hci_probe is the first example to link it and will not CONFIGURE against anything older (import_evkb_library(M2Radio ... hci) raises FATAL_ERROR on the missing subdir). 2026-09-02: Hci::service() clock-underflow fix (commands submitted from inside the drain timed out in the same pass; host test 15) -- verified fresh-user: FORCE_FETCH build + both m2_hci_probe gates against the fetched source. 2026-09-02: HciTransport::rebaud() (end()+begin()) for the BT-3 phase-0 vendor baud switch. BT-3 phase 1 adds bt/ (L2cap, BtLink, Sdp, Avdtp; Sbc in phase 3) -- first example to link it is networking/m2_hci_probe; will not CONFIGURE against anything older (import_evkb_library(M2Radio ... bt) FATAL_ERRORs on the missing subdir). 2026-09-03: bt/Sbc -- clean-room SBC ENCODER (A2DP v1.3 §12; 8 subbands, 16 blocks, joint/stereo, loudness) + host SNR tool (ffmpeg oracle, unity round-trip 63.9 dB). Additive: no firmware example LINKS Sbc yet (phase 4 AudioOutputBluetooth will), so this bump does not change any built ELF. 2026-09-03: BtLink::setLegacyPin() -- force legacy PIN (SSP off from connect) for the IW416<->ESP32 sink; used only by the m2_hci_probe BENCH build (M2_BT_LEGACY_PIN=ON), gates do not reference it. 2026-09-03: BT-3 phase 4 adds bt/Rtp + bt/MediaPacketizer + bt/A2dpSource (AudioOutputBluetooth's transport core); audio/bt_tone_test is the first consumer. 2026-09-03: BT-3 phase-4 -- MediaPacketizer m_rd two-writer race CLOSED (drain() commits via advanceRd() under a PRIMASK critical section; drops==0 is now sound not merely quiet) + framesPerPacket() accessor (bt_tone_test logs frames_per_pkt for batching verification). Additive: only bt_tone_test's behaviour is affected. 2026-09-03: L2cap::MAX_PAYLOAD made PUBLIC (value unchanged, 700) so AudioOutputBluetooth caps its media packet at the L2CAP send limit -- the REAL phase-4 stall was an oversize media packet (965 B > 700 B Tx buffer) being dropped, not flow control (found + fixed audible on silicon). 2026-09-03: L2cap::onAclTrace() -- optional raw-ACL trace hook (in/out, before demux) for the headset AVDTP DISCOVER diagnosis; off unless set, additive. 2026-09-04: BT-3/NEW-9 headset AVDTP DISCOVER fix -- L2CAP CONFIG_REQ carries an MTU option (1004) + MAX_CHANNELS 3->5; Avdtp GetAllCapabilities (0x0C) + walks the SEP list to the SBC one (the Shokz lists MPEG first) + configures Delay Reporting + accepts the peer's DelayReport; Sdp::serve()/SdpServer answer the peer's SDP query of our AudioSource; BtLink page-timeout/no-role-switch/cancel-a-silent-page (Hci::reclaimCredit) + disconnect(). Verified on SILICON: a real Shokz OpenMove reaches AVDTP STREAMING with drops=0 (clean tone), ESP32 sink no-regression; host tests l2cap 45/avdtp 55/sdp 37/btlink 23; the m2_hci_probe [avdtp] fake peer now models the Shokz, demonstrated RED five ways. 2026-09-04: MediaPacketizer::pending() -- lets AudioOutputBluetooth batch media to full packets (drain only once framesPerPacket frames are ready), cutting the ACL packet/credit rate ~5x; fixes the residual credit-starvation drops on the Shokz (silicon: 344->69 packets/s, ring high-water 7->5, drops=0 over 6+ min). 2026-09-04: BtLink suppresses Number_Of_Completed_Packets (0x13) from its event trace -- at media rate the log flooded the injected console and throttled a busy consumer's main loop (acid_box); btlink_test proves it (25 checks). No gate output changes (gates don't count hci_event lines); display/acid_box M2_BT_OUT bench is the consumer. 2026-09-04: HciTransport TX extension (5 KB, credit-bounded) -- the ACL write no longer spins on Serial2's 64-byte ring (NEW-33 fix 1; acid_box main-loop measurement: ~130 ms/s of svc was wire time). Additive; every hci/ consumer gains 5 KB of .bss. 2026-09-06: NEW-34 piece 1 -- bt/BondTable (+BondStoreEeprom.h, header-only EEPROM store at offset 4000), BtLink::setBonds/page()/the stored-key rung (Link_Key_Request_Reply, erase on 0x05/0x06, cancel-race fix), A2dpSource::setBonds (bonded-candidate walk, empty-name wildcard), NAME_MAX->NAME_LEN (POSIX macro collision via Audio.h), Hci::run reply init before BUSY; networking/m2_hci_probe[reconnect] is the first gate to need it and will not BUILD against anything older (BondTable.h missing); audio/bt_tone_test includes the headers unconditionally so BOTH its gates need this pin. 2026-09-06: NEW-34 piece 2 -- L2cap allow-list/reset/nextInbound/creditsMin; Avdtp acceptor + MediaPacketizer variable frame length; BtLink non-blocking operation engine (startInquiry/startPage/startPair/startDisconnect + tick + incoming-page/link-state/supervision); A2dpSource one-attempt-either-direction (config adoption); BtSession lifecycle policy. bt_tone_test[lifecycle], acid_box (M2_BT_OUT) and m2_hci_probe[reconnect] all use it; will not build against an older pin (BtSession.h missing). 2026-09-06: NEW-34 piece 4 -- L2cap credit-leak instrument (pktsSent/creditsReturned/starves/starveMaxMs/clampHits + tickClock, additive; no new gate). The examples log a bt_cred heartbeat line; the soak is a bench claim. 2026-09-06: NEW-34 piece 3 -- A2dpSource::setAllowAvctp() (opt-in accept of AVCTP 0x0017, additive/default-off; the bt_tone_test M2_BT_ACCEPT_AVCTP capture build uses it). 2026-09-07: NEW-34 piece 5 -- L2cap::freeSlots() (the soak slot-leak baseline; host-tested, RED-pinned; the bt_tone_test[soak] gate reads it at every loss). 2026-09-07: L2cap reassembles ACL continuation fragments on the HCI Packet_Boundary flag (a real Shokz fragments its SDP query 17+5 -- the piece-5 soak's AVDTP-stall root cause). Hci::AclFn is a SIGNATURE CHANGE: every registered ACL thunk now takes uint8_t pb after the handle and must forward it LAST to A2dpSource/L2cap::onAcl (the default makes an omission compile and silently disable reassembly); bt_tone_test/acid_box/m2_hci_probe updated together. The [media] fake peer now fragments its SDP query, so bt_tone_test[media] will not PASS against anything older. 2026-09-08: AVDTP <1.3 sinks -- Avdtp::setPeerVersion() (A2dpSource passes the SDP AudioSink version): GET_CAPABILITIES (0x02) when < 1.3, and a General Reject of GET_ALL_CAPABILITIES (0x0C) -- the 1.3 form or the legacy two-byte [tl<<4|00][00] a Bose Mini SoundLink sends -- falls back to 0x02 (silicon 2026-09-08: the Bose stalled every attempt at 0x0C, streams after). BtLink::setInquiryLap() (LIAC bench knob, bt_tone_test M2_BT_INQUIRY_LIAC). Additive; no gate output changes. 2026-09-09: NEW-41 A2DP SINK -- bt/SbcDecoder (clean-room, the encoder's mirror), Avdtp SNK personality (setLocalSep/DelayReport sending; the SOURCE now REJECTS non-16/8/loudness SET_CONFIG and advertises 0x15 -- the encoder can produce nothing else), Sdp AudioSink record (setRole(SINK)), BtLink setIdentity/wantDiscoverable/acceptUnknown, Avrcp absolute volume (GetCapabilities now lists TWO events -- the [media] peer expects the 17-byte reply, so bt_tone_test[media] will not PASS against anything older), bt/A2dpSink + bt/BtSinkSession; plus fixes found on the way: Sbc leftover-bit distribution is SUBBAND-major (every stereo/joint stream to a real sink was mis-parsed on broadband content -- encoded bytes CHANGE, the icache_bench_hw sbc_crc witness is re-recorded), Avdtp::reset() kickoff + late media-channel adoption, start() resets on a re-attempt, session state assigned before callbacks. audio/bt_sink_test is the first consumer and will not BUILD against anything older (A2dpSink.h missing). 2026-09-09 bench (iPhone): the AVRCP Target record advertises Category 2 (amplifier) in the SINK role -- iOS sends absolute volume only to a Category 2 target -- and A2dpSink OPENS AVCTP ITSELF once STREAMING (an iPhone never opens AVRCP to a sink; real speakers initiate): volume buttons now reach the WM8962. The sink gate's source peer asserts both; SOURCE-role gates unchanged. 2026-09-09 NEW-42: Avrcp::answered() + respond() reports a three-way kind (SIGNATURE change; service() is the only caller) -- bt_sink_test's heartbeat WILL print ans= from it (added in the same branch, one commit later) and from then on will not BUILD against anything older; at this pin alone no evkb source calls answered() yet. 2026-09-10 NEW-46: BtSinkSession pairing window (enterPairing/pairingOpen/canPair + PAIR_* enums) -- bt_sink_test's sketch WILL call them (next commit on the branch) and from then on will not BUILD against anything older. 2026-09-10 NEW-46 Task 1 review: PairingEnd gains PAIR_END_CANCELLED -- disconnect() cancels the window, resume() opens none (btsinksession_test Q4/Q6/Q7). Additive; no gate output changes. 2026-09-10 NEW-46 second Task 1 review: the PAIRED close moved INTO the CONNECTING->STREAMING transition, ahead of the callbacks -- an app that disconnect()s from inside the attempt callback used to get PAIR_END_CANCELLED for a link that had streamed, so the end reason tracked callback timing rather than the wire (btsinksession_test Q7 + the new P6 pin that the two timings agree). CANCELLED now means a window that never saw STREAMING. Additive; no gate output changes. 2026-09-10 NEW-46 code-quality review: enterPairing(uint32_t now, PairingReason r = PAIR_CMD) -- the reason is a LABEL and no longer reaches setPairingWindowMs(0)'s off-switch (openWindow() takes commanded/automatic as an argument of its own), and PAIR_NONE normalises to PAIR_CMD (pairingOpen() true beside pairingReason() PAIR_NONE was a contradiction the heartbeat would have printed); three ad-hoc close sites become one guarded closeWindow(). Source-compatible with the previous pin's enterPairing(now, PAIR_CMD) call shape; no gate output changes. 2026-11-05: SdioHost::begin() writes no USDHC1_VSELECT on Nosh (ARDUINO_NOSH) -- NVCC_SD1 is fixed at 1.8 V there and GPIO_AD_34 is the microSD card-detect; the EVKB path (ALT4 mux + VEND_SPEC bit 1) is byte-identical to b90d52b (objdump checked). Both rt1176 m2_sdio_probe gates pass.
teensy_declare_library(SD             PaulS_SD             https://github.com/newdigate/SD              335349b872009a7651378c1e4d954cc040405f4b .) # 2026-11-05: SD.begin(BUILTIN_SDCARD) on Nosh uses the card-detect pin NOSH_PIN_SD_CD (22, GPIO_AD_34, active low) via cdActiveLow_/cdRead(); setMediaDetectPin(pin, activeLow=false). EVKB behaviour unchanged.
teensy_declare_library(SerialFlash    SerialFlash          https://github.com/newdigate/SerialFlash     2b6f24168c1ca97af1138c4a5b10255b39c4ad0b .)
teensy_declare_library(ethernet       Ethernet             https://github.com/newdigate/Ethernet        eebbfebc699a1500864236db21d17abf3cf7535a .)
teensy_declare_library(nativeethernet NativeEthernet       https://github.com/newdigate/NativeEthernet  7f5d881d5da80540177caea760d895780478b128 .)
teensy_declare_library(fnet           FNET/src             https://github.com/newdigate/FNET            41deb998e16195cf317a2a0f3f889d33451a57ab src)
# lwip: the M.2 branch's pin, NOT master's -- master's 03dddc67 is an ANCESTOR
# of this one, and what sits between them is the W11 lwipopts bump
# (TCP_WND / TCP_SND_BUF = 8*MSS) that the M.2 throughput work depends on.
teensy_declare_library(lwip           lwip                 https://github.com/newdigate/lwip            c6b25488403d08fb5886d77e193d089c87b604c0 .)
teensy_declare_library(USBHost_t36    USBHost_t36          https://github.com/newdigate/USBHost_t36     928bfefc2c9eebcb8e01bb4fd136b2cb6d5017f8 .)
teensy_declare_library(LVGL           LVGL                 https://github.com/newdigate/LVGL            8b0799c5e9b24c13837a6b27f641488e134d895e .) # NOT Arduino-layout: use import_evkb_lvgl(), not import_evkb_library(). Bumped 2026-09-19 (NEW-55: create_db installs the PXP alphaOut sync copy for every db consumer; eDMA copy handler + host-tested band planner); earlier 2026-09-15 (create_rotated placed in flash, ITCM headroom; earlier same day: rotated present: lvgl_mipi_panel_create_rotated + lvgl_gt911_indev_create_rotated + the pure lvgl_panel_rotation.h with its host suite, acid_box landscape; earlier: 2026-08-30 flip_sync wait_us counter, NEW-23 fps diagnosis).
teensy_declare_library(SynthUI        SynthUI              https://github.com/newdigate/SynthUI         4070a36c76b58562f8921c64a44a5e7641f649de .) # NOT Arduino-layout: use import_evkb_synthui(). Bumped 2026-11-20: synthui_waveform widget for audio/dj_deck, which will not BUILD against anything older. Bumped 2026-09-16 (NEW-50: set_cue damages the bezel ring as four strips, led_draw clip-aware, draw dscs carry base.obj -- pixel-neutral, verified by all four goldens not moving; earlier: 2026-09-16 (synthui_led_button bezel cue width from the palette, NEW-25 final review -- pixel-neutral, verified by the goldens not moving; earlier: 2026-09-15 synthui_led_button widget, NEW-25; earlier: Bumped 2026-09-07 (synthui_slide_toggle widget, NEW-30; earlier: synthui_piano_key widget, NEW-28; earlier: synthui_level_meter widget, NEW-26; earlier: synthui_seven_segment widget, NEW-29; earlier: synthui_panel_button widget, NEW-27; earlier: synthui_lamp widget, NEW-24; earlier: 2026-08-30 (fader GC355 compositor -- one contour per path, NEW-23; earlier: 2026-08-29 (synthui_fader widget + drag math, NEW-23; earlier: 2026-08-28 (deferred compose for flip displays + annulus well -- tear-free pipeline; gpu well + single-contour track, delta both engines, 32 fps fenced / ~42 compute; earlier: wedge-delta, one-per-pixel composite, unrotated discs; earlier same day: synthui_rotary_knob added, old knob removed)))). History was REWRITTEN before the 2026-08-17 public push (reference/rebirth/ dropped), so every SHA before e132012 is unreachable.
teensy_declare_library(AudioCodecs    audio-codecs         https://github.com/newdigate/audio-codecs    0960cdf963769fc356be878dfae260ff4061646e .) # NOT Arduino-layout: use import_evkb_audio_codecs(). 2026-11-22: 0960cdf -- MP3 IMDCT nine-point DCT in sixteen multiplies, no output copy (Nosh, 8 s clip: decode 200 -> 188 ms; PCM differs in the last bits from a943aa9, the probe match is unchanged). 2026-11-21: a943aa9 -- MP3 synthesis window shares loads between output pairs (Nosh, 8 s clip: decode 214 -> 200 ms; PCM differs in the last bits from 8f09e99, the probe match is unchanged; 4 KB less RAM per decoder). 2026-11-20: 8f09e99 -- MP3 requantiser power table (Nosh, 8 s clip: decode 254 -> 214 ms, PCM bit-identical; 4 KB more DTCM). 2026-11-20: 0ee8dd6 -- MP3 Huffman decoding by table lookup (Nosh, 8 s clip: decode 283 -> 254 ms, PCM bit-identical; 6.7 KB more DTCM). 2026-11-20: 4238c22 -- MP3 synthesis window sums in registers and a flat DCT (Nosh, 8 s clip: decode 373 -> 283 ms; PCM differs in the last bits from 9cfbdfa, the probe match is unchanged). 2026-11-20: 9cfbdfa -- faster MP3 synthesis/IMDCT, FLAC Rice reader and spectrum FFT, plus the optional stage timers audio_codecs_probe PROBE_PROFILE needs (will not BUILD with that option against anything older). 2026-11-19: added for the DJ deck (decoders WAV/AIFF/FLAC/MP3 + preview reader, spectrum, tempo; as_reader() replaces dynamic_cast so it builds with -fno-rtti).
teensy_declare_library(VGLite         VGLite               https://github.com/newdigate/VGLite          2ecb123d9541e623dfb22fa79b753584b6d76c36 .) # NOT Arduino-layout: use import_evkb_vglite(). NXP's VGLite vendored verbatim plus this tree's bare-metal port. Since the v7 (SDK 26.06 LTS) re-vendor it is MIT THROUGHOUT -- the Apache-2.0 vg_lite_flat.{c,h} pair no longer exists upstream; NOTICE records the history.
teensy_declare_library(EEPROM         EEPROM               https://github.com/newdigate/EEPROM          477c4296040d2061c90779f2841cdb953b5aca81 .)
teensy_declare_library(Bounce2        Bounce2/src          https://github.com/PaulStoffregen/Bounce2    eb5ab9fad8a15539743315786beb8236e96c8b9a src)
# ARM upstream (not Arduino-layout; consumed via import_evkb_cmsis_dsp below).
# CMSIS-Core is a headers-only dependency of CMSIS-DSP (cmsis_compiler.h et al).
teensy_declare_library(CMSIS-DSP  CMSIS-DSP https://github.com/ARM-software/CMSIS-DSP 4b4fa8ff218ca5ac20bad71b653a37d93815f24b .) # v1.17.1
teensy_declare_library(CMSIS-Core CMSIS_6   https://github.com/ARM-software/CMSIS_6   45dab712ad84f8cbbf2b7bfc089c19088507df6f .) # v6.3.0

# --- helpers: thin aliases over the macros' declared-library API -------------
# Kept so no example CMakeLists.txt changes (≈90 call sites). Memoization,
# local-first and force-fetch all live in the macros now.
macro(evkb_library_dir NAME OUT_VAR)
    teensy_resolve_library(${NAME} ${OUT_VAR})
endmacro()

macro(import_evkb_library NAME)
    teensy_import_library(${NAME} ${ARGN})
endmacro()

# --- CMSIS-DSP shared helpers (CM7 target + CM4 image world) -----------------
# The amalgam source list and the generated collision shim live EXACTLY once,
# consumed by both import_evkb_cmsis_dsp() (CM7 static lib) and
# evkb_cmsis_dsp_cm4_sources() (CM4 image world).

# _evkb_cmsis_dsp_amalgams(<dspdir> <outvar>): the per-group amalgamation
# sources — Source/<G>/<G>.c #includes the individual files, so globbing
# Source/*/*.c would double-define every symbol.
macro(_evkb_cmsis_dsp_amalgams DSPDIR OUTVAR)
    set(${OUTVAR} "")
    # Pin bump: diff `ls Source/` against this list (a NEW upstream group
    # would otherwise be silently omitted); F16 amalgams are absent only
    # for Controller/Quaternion/Window at v1.17.1.
    foreach(_g BasicMathFunctions BayesFunctions CommonTables
               ComplexMathFunctions ControllerFunctions DistanceFunctions
               FastMathFunctions FilteringFunctions InterpolationFunctions
               MatrixFunctions QuaternionMathFunctions SVMFunctions
               StatisticsFunctions SupportFunctions TransformFunctions
               WindowFunctions)
        list(APPEND ${OUTVAR} "${DSPDIR}/Source/${_g}/${_g}.c")
        if(EXISTS "${DSPDIR}/Source/${_g}/${_g}F16.c")
            list(APPEND ${OUTVAR} "${DSPDIR}/Source/${_g}/${_g}F16.c")
        endif()
    endforeach()
endmacro()

# _evkb_cmsis_dsp_shim(<dspdir> <outdirvar>): include-order armor — a generated
# wrapper shadows <arm_math.h> so a TU may include Arduino.h and arm_math.h in
# either order. It papers over two core-vs-CMSIS clashes: (1) pins_arduino.h's
# "#define A0 16" (and A1/A2) vs the A0/A1/A2 struct members in
# dsp/controller_functions.h; (2) core_pins.h's __disable_irq()/__enable_irq()
# static inlines vs the identical definitions in CMSIS-Core's cmsis_gcc.h
# (renamed away — nothing in the DSP code calls them after the parse). The shim
# is world-agnostic: cm4_shim/Arduino.h has the same __disable_irq/__enable_irq
# inline collision that the CM7 core does.
macro(_evkb_cmsis_dsp_shim DSPDIR OUTDIRVAR)
    # file(CONFIGURE @ONLY) substitutes real variables, not macro parameters.
    set(_evkb_cmsis_shim_dspdir "${DSPDIR}")
    file(CONFIGURE OUTPUT "${CMAKE_BINARY_DIR}/evkb-cmsis-shim/arm_math.h"
         CONTENT [[
/* Generated by evkb.cmake (_evkb_cmsis_dsp_shim) - do not edit. */
#ifndef EVKB_ARM_MATH_SHIM_H
#define EVKB_ARM_MATH_SHIM_H
#pragma push_macro("A0")
#pragma push_macro("A1")
#pragma push_macro("A2")
#undef A0
#undef A1
#undef A2
#define __disable_irq __evkb_cmsis_disable_irq
#define __enable_irq  __evkb_cmsis_enable_irq
#include "@_evkb_cmsis_shim_dspdir@/Include/arm_math.h"
#undef __disable_irq
#undef __enable_irq
#pragma pop_macro("A2")
#pragma pop_macro("A1")
#pragma pop_macro("A0")
#endif
]]       @ONLY NEWLINE_STYLE UNIX)
    set(${OUTDIRVAR} "${CMAKE_BINARY_DIR}/evkb-cmsis-shim")
endmacro()

# import_evkb_cmsis_dsp(): CMSIS-DSP as a static lib target named CMSIS-DSP.
# Not Arduino-layout, so it bypasses import_arduino_library. CMSIS-Core's
# include dir is PUBLIC because <arm_math.h> reaches cmsis_compiler.h from every
# consumer TU; it is deliberately NOT added to cores or any other target.
macro(import_evkb_cmsis_dsp)
    if(NOT TARGET CMSIS-DSP)
        evkb_library_dir(CMSIS-DSP _evkb_cmsisdsp_dir)
        evkb_library_dir(CMSIS-Core _evkb_cmsiscore_dir)
        _evkb_cmsis_dsp_amalgams("${_evkb_cmsisdsp_dir}" _evkb_cmsisdsp_srcs)
        add_library(CMSIS-DSP STATIC ${_evkb_cmsisdsp_srcs})
        _evkb_cmsis_dsp_shim("${_evkb_cmsisdsp_dir}" _evkb_cmsis_shim_dir)
        target_include_directories(CMSIS-DSP
            PUBLIC  "${_evkb_cmsis_shim_dir}"
                    "${_evkb_cmsisdsp_dir}/Include"
                    "${_evkb_cmsiscore_dir}/CMSIS/Core/Include"
            PRIVATE "${_evkb_cmsisdsp_dir}/PrivateInclude")
        target_link_libraries(CMSIS-DSP PRIVATE teensy_flags)
        # CMSIS-DSP calls libm (expf/logf/sqrtf in the Bayes/Distance/SVM
        # groups). PUBLIC so -lm lands AFTER the consumer's objects on the link
        # line — the toolchain's own -lm sits before them and resolves nothing
        # (same reason the audio examples each re-link m).
        target_link_libraries(CMSIS-DSP PUBLIC m)
    endif()
endmacro()

# --- LVGL --------------------------------------------------------------------
# LVGL is 449 .c files across ~145 directories; import_arduino_library() globs
# only one level deep, so LVGL gets a dedicated target the same way CMSIS-DSP
# does. The port's display bindings are deliberately NOT compiled here — each
# example compiles the one binding it needs, so an ILI9341 sketch never pulls
# in MipiDisplay.
#
# The glob is *.c ONLY and must stay that way: src/libs/thorvg/ is 47 .cpp
# files needing a config.h that is absent from a fresh clone.
# import_evkb_lvgl([VGLITE])
#
# VGLITE opts this example into LVGL's VG_LITE draw unit on the GC355. It is
# OPT-IN, not the default, because every existing display gate has recorded
# SOFTWARE goldens and the GPU path will not reproduce them -- hardware
# antialiasing is not LVGL's mask arithmetic. Two golden sets, never one.
macro(import_evkb_lvgl)
    # ★ ARGN must be copied into a real variable before IN_LIST. In a MACRO
    # (not a function) ARGN is not a variable at all -- it is substituted
    # textually -- so `if("VGLITE" IN_LIST ARGN)` never matches and the opt-in
    # silently does nothing. That failure is invisible: the build SUCCEEDS,
    # LVGL's 19 vg_lite objects compile to zero symbols each because
    # LV_USE_DRAW_VG_LITE stayed 0, and the ELF simply has no GPU backend in
    # it. Caught here only by counting symbols in those objects.
    set(_evkb_lvgl_args ${ARGN})
    set(_evkb_lvgl_vglite OFF)
    if("VGLITE" IN_LIST _evkb_lvgl_args)
        set(_evkb_lvgl_vglite ON)
    endif()
    if(NOT TARGET LVGL)
        evkb_library_dir(LVGL _evkb_lvgl_dir)
        file(GLOB_RECURSE _evkb_lvgl_srcs CONFIGURE_DEPENDS
             "${_evkb_lvgl_dir}/lvgl/src/*.c")
        add_library(LVGL STATIC
            ${_evkb_lvgl_srcs}
            "${_evkb_lvgl_dir}/port/lvgl_rt1176.cpp")
        target_include_directories(LVGL PUBLIC
            "${_evkb_lvgl_dir}/lvgl"
            "${_evkb_lvgl_dir}/port")
        target_compile_definitions(LVGL PUBLIC LV_CONF_INCLUDE_SIMPLE=1)
        target_link_libraries(LVGL PRIVATE teensy_flags)
        # LVGL's software renderer calls libm (sqrtf/sinf/cosf in the vector,
        # gradient and transform paths). PUBLIC for the same reason CMSIS-DSP
        # does it above: -lm must land AFTER the consumer's objects on the link
        # line — the toolchain's own -lm sits before them and resolves nothing.
        # Inert today (those paths are behind disabled config), but it turns a
        # confusing undefined-reference in Task 3/4 into a non-event.
        target_link_libraries(LVGL PUBLIC m)

        if(_evkb_lvgl_vglite)
            import_evkb_vglite()
            evkb_library_dir(VGLite _evkb_vglite_dir)

            # ★ NO COMPAT SHIM, AND NO IMAGE-DECODER GUARD -- both retired with
            # the HEADER_VERSION 7 re-vendor, and it matters WHY rather than
            # just that they went.
            #
            # The shim existed because LVGL 9.4 referenced 47 names the old
            # driver did not define. v7 defines all 47, measured by
            # tools/vglite-lvgl-names.py, which is kept precisely to prove that
            # and to catch the next LVGL bump reopening a gap.
            #
            # The decoder guard existed because two SHIMMED names --
            # VG_LITE_BGR888 and VG_LITE_BGRA5658 -- were live format
            # selections, and handing a faked format to this GPU hangs it
            # silently. v7 has both formats for real, so the hazard is gone with
            # its cause. A check kept past its reason reads as protection and
            # is worse than none.
            # LV_USE_MATRIX is REQUIRED by the backend (lv_matrix_t is declared
            # only under it, and the backend's headers use it by value), and it
            # in turn requires LV_USE_FLOAT.
            #
            # ★ LV_USE_FLOAT CHANGES PIXELS -- lv_value_precise_t becomes float,
            # so angles and coordinates round differently. That is exactly why
            # this is opt-in: every software gate keeps goldens recorded with it
            # at 0, and the GPU example gets its own set. Flipping it globally
            # would move goldens tree-wide and each would need re-confirming on
            # glass.
            # ★ 64-byte draw-buffer stride, because the GC355 reports
            # gcFEATURE_BIT_VG_16PIXELS_ALIGN=1 (measured on silicon) and 16 px
            # x 4 B at LV_COLOR_DEPTH 32 is 64. LVGL allocates glyph and layer
            # buffers with these; the software defaults (stride 1, align 4) are
            # fine for a CPU renderer and feed the GPU misaligned rows, which
            # renders vector paths correctly while smearing every small blit.
            # ★ LV_USE_VECTOR_GRAPHIC is REQUIRED for gradients, not an extra:
            # lv_draw_vg_lite_fill.c compiles its gradient branch (and
            # lv_vg_lite_grad.c compiles at all) only under it. Without it
            # every gradient fill hits LV_LOG_WARN and is SKIPPED -- the build
            # succeeds, solids render, and each gradient surface is simply
            # absent, which presents as wrong COLOURS, not missing shapes:
            # the knob face became its semi-transparent cap composited on the
            # screen background. Found by a primitive-isolation scene
            # (GRADPROBE) after two sessions of chasing blend/premultiply
            # theories. ThorVG stays OFF; this enables only LVGL's own
            # vector API, which the backend maps to the GPU.
            # ★ The EXT linear-gradient path is DISABLED against this driver,
            # by contract mismatch measured on silicon: the GC355 v7
            # vg_lite_update_linear_grad() consumes grad->matrix (NXP's own
            # example assigns it immediately before the call), but LVGL 9.4
            # zeroes the item and only assigns the matrix at DRAW time -- so
            # update sees a zero matrix, the transformed endpoints have
            # length 0, and it returns INVALID_ARGUMENT. LVGL then trips its
            # own create-failure assert (grad_item_pool_free, item->ctx) and
            # the firmware halts: the symptom is a nearly-empty frame, not a
            # bad gradient. LVGL's sequence fits the newer GC555-style API;
            # this knob exists in LVGL precisely for that split. The basic
            # 256-entry-ramp path (vg_lite_draw_grad) is the one this driver
            # and LVGL agree on.
            # ★ VLC_OP_CLOSE is removed from emitted paths ("Workaround for
            # NXP", LVGL's words). Measured on the GC355: a rect carrying
            # BOTH a gradient fill and a border -- the knob-face recipe --
            # rendered its interior flooded with border colour plus banding
            # and rightward streaks, while the identical borderless gradient
            # beside it was pixel-perfect and every API call reported
            # success. With CLOSE removed the same tile renders correctly.
            # Isolated by the GRADPROBE scene, one primitive per tile.
            # ★ Stroke cache 128, not the default 32: the 16-knob scene draws
            # more distinct strokes per frame than 32, and at that boundary
            # the SECOND animated refresh LIVELOCKED -- CPU cycling
            # draw-task/heap code forever, GPU idle, LVGL log empty, every
            # status green. At 128 the same scene ran 64/64 refreshes. The
            # golden frame is unaffected (first frame never evicts).
            target_compile_definitions(LVGL PUBLIC
                LV_USE_DRAW_VG_LITE=1
                LV_USE_MATRIX=1
                LV_USE_FLOAT=1
                LV_USE_VECTOR_GRAPHIC=1
                LV_VG_LITE_DISABLE_LINEAR_GRADIENT_EXT=1
                LV_VG_LITE_DISABLE_VLC_OP_CLOSE=1
                LV_VG_LITE_STROKE_CACHE_CNT=128
                LV_DRAW_BUF_STRIDE_ALIGN=64
                LV_DRAW_BUF_ALIGN=64)
            # ★ The GPU-mode LVGL runs XIP from flash, not ITCM. Enabling
            # LV_USE_VECTOR_GRAPHIC overflowed the 256K ITCM by 25K; on this
            # path LVGL executes per draw-call (the GPU does the pixels), so
            # flash residency is the cheap place to give that back.
            # imxrt1176.ld routes `*libLVGL_flash.a:(.text*)` to .text.progmem
            # BY THIS NAME -- rename here and there together. Software builds
            # keep the default archive name and their ITCM placement, so the
            # fps baseline is not quietly slowed to make the GPU build fit.
            set_target_properties(LVGL PROPERTIES OUTPUT_NAME "LVGL_flash")
            target_link_libraries(LVGL PUBLIC VGLite)
        endif()
    endif()
endmacro()

# --- VGLite ------------------------------------------------------------------
# Vivante VGLite (MIT) for the GC355, plus this tree's bare-metal port. A plain
# STATIC target for the same reason LVGL is: consumers need the PUBLIC include
# dirs, which teensy_target_link_libraries() would not propagate (it rewrites
# each name to <name>.o).
#
# VG_DRIVER_SINGLE_THREAD is PUBLIC and load-bearing: it is honoured by the
# vendored core and by inc/vg_lite_hal.h, and it is what reduces the port layer
# to the functions port/baremetal/ actually implements. Drop it and the link
# fails on the multi-threaded entry points.
macro(import_evkb_vglite)
    if(NOT TARGET VGLite)
        # Pushed 2026-08-17, so this resolves like any other library: local
        # checkout first, pinned fetch otherwise. The LOCAL-ONLY FATAL_ERROR
        # guard that stood here until then is gone.
        evkb_library_dir(VGLite _evkb_vglite_dir)
        file(GLOB _evkb_vglite_srcs CONFIGURE_DEPENDS
             "${_evkb_vglite_dir}/VGLite/*.c"
             "${_evkb_vglite_dir}/VGLiteKernel/*.c"
             "${_evkb_vglite_dir}/port/baremetal/*.c")
        add_library(VGLite STATIC ${_evkb_vglite_srcs})
        target_include_directories(VGLite PUBLIC
             "${_evkb_vglite_dir}/inc"
             "${_evkb_vglite_dir}/VGLite"
             "${_evkb_vglite_dir}/VGLiteKernel"
             "${_evkb_vglite_dir}/port/baremetal"
             # port/ itself carries vglite_guard.h -- our guard layer, which is
             # OS-independent (pure path validation + a TRY macro), so it sits
             # beside baremetal/ rather than inside it.
             "${_evkb_vglite_dir}/port")
        # ★ HEADER_VERSION 7 selects the SILICON's capabilities at COMPILE time
        # from Series/<chip>/<rev>/vg_lite_options.h, dispatched through
        # VG_LITE_OPTIONS. The vendored VGLite/vg_lite_options.h is only a
        # template (`<Series/GCID_REV_CID/vg_lite_options.h>`), so the real path
        # must be supplied here or the driver's gcFEATURE_VG_* constants do not
        # exist -- 70 compile errors, all "did you mean gcFEATURE_BIT_VG_...".
        #
        # ★ THE REVISION IS NOT COSMETIC. vg_lite_init() compares CHIPID,
        # REVISION, CID and ECOID against the real registers and returns
        # VG_LITE_NOT_SUPPORT on ANY mismatch. The two gc355 headers differ
        # ONLY in REVISION (0x1215 vs 0x1216) -- every feature flag is
        # identical -- so a wrong pick costs nothing but a clean, self-
        # diagnosing init failure that prints both sides. vglite_probe reads
        # the registers before init precisely so the board can settle it.
        set(EVKB_VGLITE_SERIES "gc355/0x0_1216" CACHE STRING
            "VGLite Series options dir: <chip>/<rev> under VGLite/Series")
        # The dispatch header wants GCID_REV_CID and builds the include path
        # itself; it #errors by name if unset, which is how this was found.
        target_compile_definitions(VGLite PUBLIC
            VG_DRIVER_SINGLE_THREAD=1
            GCID_REV_CID=${EVKB_VGLITE_SERIES})
        target_link_libraries(VGLite PRIVATE teensy_flags)
        target_link_libraries(VGLite PUBLIC m)
    endif()
endmacro()

# --- SynthUI -----------------------------------------------------------------
# Plain STATIC target like LVGL/CMSIS-DSP: the widgets #include <lvgl.h>, whose
# include dirs only propagate through a real target_link_libraries edge --
# teensy_target_link_libraries() would rewrite the name to SynthUI.o and lose
# them.  PUBLIC LVGL so consumers get lvgl.h and -lm transitively.
macro(import_evkb_synthui)
    if(NOT TARGET SynthUI)
        # Pushed 2026-08-17, so this resolves like any other library: local
        # checkout first, pinned fetch otherwise. The LOCAL-ONLY FATAL_ERROR
        # guard that stood here until then is gone.
        # ★ The pinned SHA moved by more than a commit at that push: the repo's
        # history was rewritten to drop reference/rebirth/ (rights unclear)
        # before it went public, so every SynthUI SHA before e132012 is
        # unreachable. Don't "restore" an older pin from git history here.
        import_evkb_lvgl()
        evkb_library_dir(SynthUI _evkb_synthui_dir)
        file(GLOB _evkb_synthui_src CONFIGURE_DEPENDS
             "${_evkb_synthui_dir}/src/*.cpp")
        add_library(SynthUI STATIC ${_evkb_synthui_src})
        target_include_directories(SynthUI PUBLIC "${_evkb_synthui_dir}/src")
        # m explicit, not just borrowed from LVGL's PUBLIC m above (that link's
        # own comment calls it "inert today", i.e. removable): Task 5's draw
        # port calls cosf/sinf/lroundf directly, so SynthUI needs its own claim
        # on libm regardless of what LVGL keeps.
        target_link_libraries(SynthUI PUBLIC LVGL m)
        target_link_libraries(SynthUI PRIVATE teensy_flags)
        # Optional flavor: import_evkb_synthui(VGLITE) additionally compiles
        # src/vglite/ (the synthui_rotary_knob GPU compositor) and links the
        # VGLite driver. The plain call is byte-for-byte the old behavior --
        # the core glob above is non-recursive, so src/vglite/ is invisible to
        # it, and the core references the compositor only through the one bool
        # the compositor sets, so neither direction has undefined symbols.
        # LVGL stays the SOFTWARE renderer either way (LV_USE_DRAW_VG_LITE
        # untouched): the GPU is reached by direct vg_lite calls behind a
        # runtime probe -- the one-ELF-both-outcomes pattern rotary_knob_bench
        # proved, NOT vglite_lvgl_test's build split.
        set(_evkb_synthui_args ${ARGN})
        if("VGLITE" IN_LIST _evkb_synthui_args)
            import_evkb_vglite()
            file(GLOB _evkb_synthui_gpu_src CONFIGURE_DEPENDS
                 "${_evkb_synthui_dir}/src/vglite/*.cpp")
            target_sources(SynthUI PRIVATE ${_evkb_synthui_gpu_src})
            target_include_directories(SynthUI PUBLIC
                 "${_evkb_synthui_dir}/src/vglite")
            target_link_libraries(SynthUI PUBLIC VGLite)
        endif()
        unset(_evkb_synthui_args)
    endif()
endmacro()

# CMSIS-DSP for CM4 images: the image world compiles per-source (no CMake
# targets), so expose the amalgam source list + include dirs for
# teensy_add_cm4_image(SOURCES ... INCLUDE_DIRS ...). Reuses the same pinned
# fetch and the same generated collision-shim dir as the CM7 target (the shim
# is world-agnostic: cm4_shim/Arduino.h has the same __disable_irq/__enable_irq
# inline collision with cmsis_gcc.h that the CM7 core does).
macro(evkb_cmsis_dsp_cm4_sources OUT_SRCS OUT_INCS)
    evkb_library_dir(CMSIS-DSP _evkb_cmsisdsp_dir)
    evkb_library_dir(CMSIS-Core _evkb_cmsiscore_dir)
    _evkb_cmsis_dsp_amalgams("${_evkb_cmsisdsp_dir}" ${OUT_SRCS})
    _evkb_cmsis_dsp_shim("${_evkb_cmsisdsp_dir}" _evkb_cmsis_shim_dir)
    set(${OUT_INCS}
        "${_evkb_cmsis_shim_dir}"
        "${_evkb_cmsisdsp_dir}/Include"
        "${_evkb_cmsisdsp_dir}/PrivateInclude"
        "${_evkb_cmsiscore_dir}/CMSIS/Core/Include")
endmacro()

# Build-time audio-ownership exclusivity (spec §4): a firmware claims audio
# for exactly one core. Called by convention from gate CMakeLists that compile
# SAI I/O node sources.
macro(evkb_claim_audio_owner CORE)
    get_property(_owner GLOBAL PROPERTY EVKB_AUDIO_OWNER)
    if(_owner AND NOT _owner STREQUAL "${CORE}")
        message(FATAL_ERROR "audio owner already claimed by ${_owner}; cannot also claim ${CORE} (one core owns audio per firmware)")
    endif()
    set_property(GLOBAL PROPERTY EVKB_AUDIO_OWNER "${CORE}")
endmacro()

# --- audio-codecs --------------------------------------------------------------
# github.com/newdigate/audio-codecs: C++17 decoders and analysis engines, laid
# out as include/ + src/ (not an Arduino library).  Only what the firmware
# uses is compiled, from an EXPLICIT list -- no encoders, no AAC / MP4 / Ogg /
# Vorbis (they allocate from the heap, which is small and in OCRAM here), no
# slice engine, no preview GENERATOR (the deck builds its peaks during decode).
# Link with:  target_link_libraries(<name>.elf AudioCodecs stdc++ m)
macro(import_evkb_audio_codecs)
    if(NOT TARGET AudioCodecs)
        teensy_set_dynamic_properties()   # ensure teensy_flags exists
        evkb_library_dir(AudioCodecs _evkb_ac_dir)
        set(_evkb_ac_src
            src/core/bit_reader.cpp
            src/core/fft.cpp
            src/wav/g711.cpp
            src/wav/sample_converter.cpp
            src/wav/decoder/wav_parser.cpp
            src/wav/decoder/wav_decoder.cpp
            src/aiff/ieee80.cpp
            src/aiff/sample_converter.cpp
            src/aiff/decoder/aiff_parser.cpp
            src/aiff/decoder/aiff_decoder.cpp
            src/flac/crc.cpp
            src/flac/md5.cpp
            src/flac/metadata.cpp
            src/flac/decoder/rice_decoder.cpp
            src/flac/decoder/subframe_decoder.cpp
            src/flac/decoder/channel_decorrelator.cpp
            src/flac/decoder/flac_decoder.cpp
            src/flac/encoder/fixed_predictor.cpp   # the decoder restores fixed-predictor subframes with it
            src/mp3/mp3_tables.cpp
            src/mp3/decoder/bit_reservoir.cpp
            src/mp3/decoder/huffman_decoder.cpp
            src/mp3/decoder/requantizer.cpp
            src/mp3/decoder/imdct.cpp
            src/mp3/decoder/synthesis_filter.cpp
            src/mp3/decoder/mp3_decoder.cpp
            src/preview/preview_stream.cpp
            src/preview/preview_reader.cpp
            src/spectrum/desktop_fft.cpp
            src/spectrum/spectrum_filterbank.cpp
            src/spectrum/spectrum_generator.cpp
            src/spectrum/spectrum_reader.cpp
            src/tempo/tempo_novelty.cpp
            src/tempo/tempo_inducer.cpp
            src/tempo/tempo_refiner.cpp
            src/tempo/tempo_generator.cpp
            src/tempo/tempo_reader.cpp)
        list(TRANSFORM _evkb_ac_src PREPEND "${_evkb_ac_dir}/")
        add_library(AudioCodecs STATIC ${_evkb_ac_src})
        target_include_directories(AudioCodecs PUBLIC
            "${_evkb_ac_dir}/include" "${_evkb_ac_dir}")
        target_compile_options(AudioCodecs PRIVATE -std=gnu++17)
        target_link_libraries(AudioCodecs PRIVATE teensy_flags)
        unset(_evkb_ac_src)
    endif()
endmacro()

# import_evkb_audio_full(): build the ENTIRE Audio fork as one `Audio` library
# target for the CM7, with every dependency's headers on the global compile
# path so `#include <Audio.h>` resolves and every node .cpp compiles. Unlike the
# cherry-picking gates, this globs all 87 sources (import_arduino_library) — so
# every node must compile clean on RT1176 (empty-on-1176 nodes -> empty objects;
# --gc-sections drops the unused ones at link).
macro(import_evkb_audio_full)
    if(NOT TARGET Audio)
        # 1. CMSIS-DSP: build the lib AND put the shim+Include dirs on teensy_flags
        #    so the Audio nodes that #include <arm_math.h> compile. The shim dir
        #    MUST be first (intercepts the core's A0-A2/IRQ-inline collisions).
        import_evkb_cmsis_dsp()
        evkb_cmsis_dsp_cm4_sources(_evkb_audio_cmsis_srcs _evkb_audio_cmsis_incs)
        # (evkb_cmsis_dsp_cm4_sources returns the SAME include dir list the CM4
        #  path uses: shim, DSP/Include, DSP/PrivateInclude, Core/Include — the
        #  shim is first. We reuse only the include list, not the sources.)
        teensy_set_dynamic_properties()   # ensure teensy_flags exists
        foreach(_inc ${_evkb_audio_cmsis_incs})
            target_include_directories(teensy_flags INTERFACE "${_inc}")
        endforeach()
        # 2. The peripheral-lib deps Audio's headers reach (Wire/SD/SdFat/
        #    SerialFlash/USBHost_t36/EEPROM). import_evkb_library adds each lib
        #    root to teensy_flags (global) and creates its target; the linker
        #    RESCAN group resolves cross-refs regardless of order. EEPROM is
        #    needed because USBHost_t36's bluetooth.cpp #includes <EEPROM.h> —
        #    every other example that imports USBHost_t36 pairs it with EEPROM
        #    for the same reason (see e.g. usb_host_hid_test/CMakeLists.txt).
        import_evkb_library(Wire)
        import_evkb_library(SPI)
        import_evkb_library(SdFat src)
        import_evkb_library(SD src)
        import_evkb_library(SerialFlash)
        import_evkb_library(USBHost_t36)
        import_evkb_library(EEPROM)
        # 3. The whole Audio fork (root globs 87 .cpp/6 .c; utility/ adds 2).
        import_evkb_library(Audio utility)
    endif()
endmacro()

# --- the core (every example needs it) ---------------------------------------
evkb_library_dir(cores EVKB_CORES_DIR)
# A core directory that exists but carries no core is otherwise diagnosed
# hundreds of lines later as "Arduino.h: No such file or directory".
if(NOT EXISTS "${EVKB_CORES_DIR}/core_pins.h")
    message(FATAL_ERROR "resolved core at '${EVKB_CORES_DIR}' has no core_pins.h — stale or empty ${EVKB_BOARD} core checkout?")
endif()
# The Nosh board needs a core that knows it (teensy-cores >= 9fa7f4b, 2026-11-03:
# imxrt1176_nosh.ld + the ARDUINO_NOSH branches). An older core would fail much
# later with "cannot open linker script imxrt1176_nosh.ld"; name it here. The
# pinned fetch fallback (`cores` in the manifest above) predates it, so until that
# pin is bumped nosh builds need the LOCAL teensy-cores checkout.
if(EVKB_BOARD STREQUAL "nosh" AND NOT EXISTS "${EVKB_CORES_DIR}/imxrt1176_nosh.ld")
    message(FATAL_ERROR "EVKB_BOARD=nosh: core at '${EVKB_CORES_DIR}' has no imxrt1176_nosh.ld — "
        "it predates Nosh support (teensy-cores 9fa7f4b); update the checkout or the cores pin")
endif()
# Re-point COREPATH at the resolved core (replacing the pre-include value set
# above). MUST happen BEFORE the first import_arduino_library call — that call
# runs teensy_set_dynamic_properties once, baking COREPATH into the link flags.
# Trailing slash required: the macros build LINKER_FILE as
# "${COREPATH}imxrt1176.ld" (117) or "${COREPATH}imxrt1060_evkb.ld" (42).
set(COREPATH "${EVKB_CORES_DIR}/" CACHE STRING "resolved core path" FORCE)
# CMP0126 (NEW here): the cache FORCE above does not remove the pre-include
# NORMAL COREPATH variable, which would otherwise shadow the cache for every
# later read — on the fetch path that put the placeholder on the link line.
set(COREPATH "${EVKB_CORES_DIR}/")
import_arduino_library(cores "${EVKB_CORES_DIR}")
