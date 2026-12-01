# Smart House Climate and Safety Automation Controller (VHDL / Zybo Z7-10)

An autonomous, hardware-driven smart-house climate, perimeter security, ambient lighting, and emergency safety controller implemented in structural and behavioural VHDL for the **Digilent Zybo Z7-10** (`xc7z010clg400-1`) FPGA development board.

Developed for **PDE3115 – SoC Design & Implementation (Coursework 1)**, Middlesex University.

---

## Architecture Overview

The top-level entity [`SmartHouse_Controller`](src/smarthouse_controller.vhd) uses a structural architecture composed of three interconnected units:

1. **`SmartHouse_Control_Unit`** — Central 4-state Finite State Machine (FSM), clock dividers (`125 MHz` base clock), `10-bit` free-running PWM counter, ROM address/page sequencer, and global safety interlock logic.
2. **`SmartHouse_Waveform_ROM`** — Dual-page internal lookup table (`2 × 32 × 10-bit`) storing:
   - **Page 0 (`sw(3) = '0'`)**: Exponential gamma-corrected breathing curve (`0 → 1023 → 316`).
   - **Page 1 (`sw(3) = '1'`)**: Linear sawtooth staircase (`0 → 1023` in steps of `33`).
3. **`SmartHouse_Output_Unit`** — Combinational output stage driving the 4 user LEDs (`led(3 downto 0)`) and tri-colour RGB HUD (`rgb_r`, `rgb_g`, `rgb_b`) with priority handling for manual overrides, emergency interlock, and master reset.

---

## Operating Modes & Controls

The FSM selects the active mode synchronously from `sw(1 downto 0)`:

| `sw(1 downto 0)` | State | User LEDs (`led(3 downto 0)`) | RGB HUD (`rgb_r`, `rgb_g`, `rgb_b`) | Modifiers & Overrides |
| :--- | :--- | :--- | :--- | :--- |
| `"00"` | `MODE_HVAC` | Ring counter (`0001 → 0010 → 0100 → 1000 → …`) | Dim steady Green (~5% PWM duty cycle: `51 / 1024`) | `sw(2)` speed select; `btn(3:1)` force `led(3:1)` high |
| `"01"` | `MODE_SCANNER` | Ping-pong bounce (`0001 ↔ 1000`) | Solid Blue (moving toward bit 3) / Amber-Yellow (toward bit 0) | `sw(2)` speed select; `btn(3:1)` force `led(3:1)` high |
| `"10"` | `MODE_WELCOME` | All ON (`"1111"`) | Red channel breathing via `SmartHouse_Waveform_ROM` | `sw(2)` ROM rate; `sw(3)` selects Page 0 (gamma) / Page 1 (linear) |
| `"11"` | `MODE_ALERT` | Synchronised flash (`"1111"` ↔ `"0000"`) | Red channel full-intensity flash in anti-phase with `led` | Fixed `CLK_DIV_ALERT` strobe period |

### Priority & Safety Controls

1. **Master Reset (`btn0 = '1'`)** — Highest priority; asynchronously resets all internal registers and forces all user LEDs and RGB channels OFF.
2. **Global Safety Interlock (`btn(3 downto 1) = "111"`)** — Pressing all three buttons simultaneously in any mode freezes normal FSM counters, turns off `led(3 downto 0)`, and flashes high-intensity Red on `rgb_r` until released.

---

## Hardware Pinout (Digilent Zybo Z7-10)

Defined in [`constraints/zybo_z7_10.xdc`](constraints/zybo_z7_10.xdc):

| Signal | Direction | Package Pin | I/O Standard | Function |
| :--- | :--- | :--- | :--- | :--- |
| `clk` | `in` | `K17` | `LVCMOS33` | 125 MHz system clock (`8.00 ns` period) |
| `sw[3:0]` | `in` | `T16`, `W13`, `P15`, `G15` | `LVCMOS33` | Mode select (`sw[1:0]`), speed (`sw[2]`), ROM page (`sw[3]`) |
| `btn0` | `in` | `K18` | `LVCMOS33` | Master asynchronous reset |
| `btn[3:1]` | `in` | `Y16`, `K19`, `P16` | `LVCMOS33` | Manual zone overrides / 3-button emergency interlock |
| `led[3:0]` | `out` | `D18`, `G14`, `M15`, `M14` | `LVCMOS33` | 4-bit zone status display |
| `rgb_r`, `rgb_g`, `rgb_b` | `out` | `V16`, `F17`, `M17` | `LVCMOS33` | RGB LED 6 central HUD indicator |

---

## Synthesis Utilization (`xc7z010clg400-1`)

From [`reports/synthesis_utilization.rpt`](reports/synthesis_utilization.rpt) (Vivado `v2026.1`):

| Resource | Used | Available | Utilization |
| :--- | :---: | :---: | :---: |
| Slice LUTs | 201 | 17,600 | 1.14% |
| Slice Registers (FFs) | 123 (`121 FDCE`, `2 FDPE`) | 35,200 | 0.35% |
| Latches | 0 | 35,200 | 0.00% |
| Block RAM / DSPs | 0 / 0 | 60 / 80 | 0.00% |
| Bonded IOBs | 16 | 100 | 16.00% |
| BUFGCTRL | 1 | 32 | 3.13% |

---

## Simulation & Verification

Two VHDL testbenches are included under [`sim/`](sim/):

- [`sim/tb_smarthouse_assertions.vhd`](sim/tb_smarthouse_assertions.vhd) (`Course_simulation`) — Self-checking testbench with scaled clock-divider generics verifying 12 scenarios with `assert` checks (reset, HVAC ring counter, `btn(2)` override, Scanner bounce & high-speed mode, Welcome gamma/linear ROM modes, Alert anti-phase flash, Emergency interlock across modes, recovery, and reset-during-emergency).
- [`sim/tb_smarthouse_waveform.vhd`](sim/tb_smarthouse_waveform.vhd) (`tb_smart_house`) — Continuous stimulus testbench for full waveform inspection across all operating modes.

---

## Interactive Web Simulator (GitHub Pages Ready)

An interactive virtual **Digilent Zybo Z7-10** simulator is included in [`docs/index.html`](docs/index.html) ([`docs/styles.css`](docs/styles.css), [`docs/simulator.js`](docs/simulator.js)). It mirrors the exact FSM transitions, clock divider timings, `SmartHouse_Waveform_ROM` lookup curves, manual button overrides, and 3-button safety interlock from `SmartHouse_Controller.vhd`, complete with a live waveform trace.

- **Run locally**: Open `docs/index.html` in any web browser.
- **Publish on GitHub Pages**: After pushing to GitHub, go to **Settings → Pages**, choose **Deploy from a branch**, select `main` and `/docs`, and click **Save**.

---

## Hardware Verification (Zybo Z7-10)

Physical deployment captures on the Digilent Zybo Z7-10 board verifying all four FSM modes and manual pushbutton overrides:

| Mode / Test Case | Board Capture | Mode / Test Case | Board Capture |
| :--- | :---: | :--- | :---: |
| **`MODE_HVAC`** (`sw="0000"`)<br>Ring counter (`LD0` active) + dim Green HUD | ![HVAC Mode](assets/hvac_mode_green_hud.jpg) | **`MODE_SCANNER`** (`sw="0001"`)<br>Scanning toward `LD3` + solid Blue HUD | ![Scanner Blue](assets/scanner_mode_blue_hud.jpg) |
| **`MODE_SCANNER`** (`sw="0001"`)<br>Returning toward `LD0` + solid Amber HUD | ![Scanner Amber](assets/scanner_mode_amber_hud.jpg) | **`MODE_WELCOME`** (`sw="0010"`)<br>All LEDs ON (`1111`) + Red breathing HUD | ![Welcome Mode](assets/welcome_mode_red_breathing.jpg) |
| **`MODE_ALERT`** (`sw="0011"`)<br>Anti-phase alarm (`led="0000"`, Red HUD ON) | ![Alert Mode](assets/alert_mode_antiphase_red.jpg) | **Manual Override (`BTN1`)**<br>`MODE_HVAC` with `LD1` forced HIGH | ![BTN1 Override](assets/hvac_override_btn1.jpg) |
| **Manual Override (`BTN2`)**<br>`MODE_HVAC` with `LD2` forced HIGH | ![BTN2 Override](assets/hvac_override_btn2.jpg) | **Manual Override (`BTN3`)**<br>`MODE_HVAC` with `LD3` forced HIGH | ![BTN3 Override](assets/hvac_override_btn3.jpg) |

---

## Documentation

- **Technical Report**: [docs/PDE3115_CW1_Technical_Report.pdf](docs/PDE3115_CW1_Technical_Report.pdf) — Full design methodology, FSM diagrams, timing calculations, XSim verification, and Zybo Z7-10 hardware results.
- **Coursework Brief**: [docs/PDE3115_CW1_Coursework_Brief.pdf](docs/PDE3115_CW1_Coursework_Brief.pdf) — PDE3115 Coursework 1 system specification.

---

## Repository Structure

```text
.
├── .gitignore
├── README.md
├── assets/                          # Zybo Z7-10 hardware verification photos
│   ├── alert_mode_antiphase_red.jpg
│   ├── hvac_mode_green_hud.jpg
│   ├── hvac_override_btn1.jpg
│   ├── hvac_override_btn2.jpg
│   ├── hvac_override_btn3.jpg
│   ├── scanner_mode_amber_hud.jpg
│   ├── scanner_mode_blue_hud.jpg
│   └── welcome_mode_red_breathing.jpg
├── constraints/
│   └── zybo_z7_10.xdc
├── docs/
│   ├── index.html                   # Interactive Zybo Z7-10 web simulator
│   ├── styles.css
│   ├── simulator.js
│   ├── PDE3115_CW1_Coursework_Brief.pdf
│   └── PDE3115_CW1_Technical_Report.pdf
├── reports/
│   └── synthesis_utilization.rpt
├── scripts/
│   └── create_vivado_project.tcl
├── sim/
│   ├── tb_smarthouse_assertions.vhd
│   └── tb_smarthouse_waveform.vhd
└── src/
    └── smarthouse_controller.vhd
```

---

## Rebuilding in Vivado

Build artifacts (`*.cache`, `*.runs`, `*.sim`, `.Xil`, etc.) are excluded via `.gitignore`. To recreate the Vivado project locally:

```tcl
vivado -mode batch -source scripts/create_vivado_project.tcl
```

Then open `vivado_project/smarthouse_controller.xpr` in Vivado to run behavioural simulation (`Course_simulation`), synthesis, implementation, or bitstream generation.
