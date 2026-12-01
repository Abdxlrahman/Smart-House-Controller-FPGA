// Behavioral simulation engine matching SmartHouse_Controller.vhd
// Clock base: 125 MHz -> CLK_DIV_NORMAL = 62,500,000 (0.50 s),
// CLK_DIV_HIGH = 15,625,000 (0.125 s), CLK_DIV_ALERT = 31,250,000 (0.25 s),
// CLK_DIV_ROM_NORMAL = 5,000,000 (0.04 s), CLK_DIV_ROM_HIGH = 1,250,000 (0.01 s).

(function () {
  const CLK_HZ = 125_000_000;
  const CLK_DIV_NORMAL = 62_500_000;
  const CLK_DIV_HIGH = 15_625_000;
  const CLK_DIV_ALERT = 31_250_000;
  const CLK_DIV_ROM_NORMAL = 5_000_000;
  const CLK_DIV_ROM_HIGH = 1_250_000;

  // Exact 2 x 32 x 10-bit ROM LUT from SmartHouse_Waveform_ROM
  const WAVEFORM_ROM = [
    // Page 0: Exponential gamma-corrected breathing curve
    [
      0, 2, 5, 9, 15, 23, 34, 47,
      64, 85, 110, 139, 174, 215, 262, 316,
      377, 446, 523, 608, 703, 807, 921, 1023,
      921, 807, 703, 608, 523, 446, 377, 316
    ],
    // Page 1: Linear sawtooth staircase
    [
      0, 33, 66, 99, 132, 165, 198, 231,
      264, 297, 330, 363, 396, 429, 462, 495,
      528, 561, 594, 627, 660, 693, 726, 759,
      792, 825, 858, 891, 924, 957, 990, 1023
    ]
  ];

  const MODES = ["MODE_HVAC", "MODE_SCANNER", "MODE_WELCOME", "MODE_ALERT"];

  // Hardware Inputs
  const sw = [0, 0, 0, 0]; // sw[0..3]
  const btnMomentary = [0, 0, 0, 0]; // btn0, btn1, btn2, btn3
  const btnLatched = [0, 0, 0, 0];
  let interlockForced = false;

  // Internal Registers (matching SmartHouse_Control_Unit)
  let currentState = 0;
  let ledPattern = 0b0001;
  let direction = 0; // 0: toward bit 3, 1: toward bit 0
  let clkDiv = 0;
  let alertDiv = 0;
  let alertFlash = 0;
  let emergencyDiv = 0;
  let emergencyFlash = 1;
  let romAddress = 0;
  let romDiv = 0;

  // Simulation runtime
  let simPaused = false;
  let simSpeed = 1;
  let simTimeSec = 0;
  let lastFrameMs = performance.now();

  // Waveform history buffer
  const MAX_SAMPLES = 240;
  const waveHistory = [];
  let waveSampleAccum = 0;

  // DOM Elements
  const ledEls = [0, 1, 2, 3].map((i) => document.getElementById(`led-${i}`));
  const rgbCoreEl = document.getElementById("rgb-led-core");
  const valRgbR = document.getElementById("val-rgb-r");
  const valRgbG = document.getElementById("val-rgb-g");
  const valRgbB = document.getElementById("val-rgb-b");
  const hudDescEl = document.getElementById("hud-desc");
  const statePillEl = document.getElementById("state-pill");

  const regStateEl = document.getElementById("reg-state");
  const regSwEl = document.getElementById("reg-sw");
  const regLedEl = document.getElementById("reg-led");
  const regDirEl = document.getElementById("reg-dir");
  const regSpeedEl = document.getElementById("reg-speed");
  const regEmergEl = document.getElementById("reg-emerg");
  const regRomEl = document.getElementById("reg-rom");
  const regDutyEl = document.getElementById("reg-duty");
  const simTimeEl = document.getElementById("sim-time-readout");
  const romPageLabelEl = document.getElementById("rom-page-label");

  const romCanvas = document.getElementById("rom-canvas");
  const romCtx = romCanvas.getContext("2d");
  const waveCanvas = document.getElementById("wave-canvas");
  const waveCtx = waveCanvas.getContext("2d");

  function getBtn(i) {
    if (i >= 1 && i <= 3 && interlockForced) return 1;
    return (btnMomentary[i] || btnLatched[i]) ? 1 : 0;
  }

  function getNextState() {
    return (sw[1] << 1) | sw[0];
  }

  function stepClockCycles(cycles) {
    const btn0 = getBtn(0);
    const emergency = (getBtn(1) && getBtn(2) && getBtn(3)) ? 1 : 0;

    if (btn0 === 1) {
      currentState = 0;
      ledPattern = 0b0001;
      direction = 0;
      clkDiv = 0;
      alertDiv = 0;
      alertFlash = 0;
      emergencyDiv = 0;
      emergencyFlash = 1;
      romDiv = 0;
      romAddress = 0;
      return;
    }

    // Emergency flash counter runs separately when emergency = 1
    if (emergency === 1) {
      emergencyDiv += cycles;
      while (emergencyDiv >= CLK_DIV_ALERT) {
        emergencyDiv -= CLK_DIV_ALERT;
        emergencyFlash = emergencyFlash ? 0 : 1;
      }
      // Priority 2: Freeze normal counters and FSM
      return;
    } else {
      emergencyDiv = 0;
      emergencyFlash = 1;
    }

    // Normal operation: update alert timer if in MODE_ALERT
    if (currentState === 3) {
      alertDiv += cycles;
      while (alertDiv >= CLK_DIV_ALERT) {
        alertDiv -= CLK_DIV_ALERT;
        alertFlash = alertFlash ? 0 : 1;
      }
    } else {
      alertDiv = 0;
      alertFlash = 0;
    }

    const nextState = getNextState();
    if (currentState !== nextState) {
      currentState = nextState;
      clkDiv = 0;
      romDiv = 0;
      romAddress = 0;
      ledPattern = 0b0001;
      direction = 0;
      return;
    }

    const speedLimit = sw[2] === 0 ? CLK_DIV_NORMAL : CLK_DIV_HIGH;
    const romSpeedLimit = sw[2] === 0 ? CLK_DIV_ROM_NORMAL : CLK_DIV_ROM_HIGH;

    switch (currentState) {
      case 0: // MODE_HVAC
        romDiv = 0;
        romAddress = 0;
        clkDiv += cycles;
        while (clkDiv >= speedLimit) {
          clkDiv -= speedLimit;
          if (ledPattern === 0b1000) {
            ledPattern = 0b0001;
          } else {
            ledPattern = (ledPattern << 1) & 0b1111;
          }
        }
        break;

      case 1: // MODE_SCANNER
        romDiv = 0;
        romAddress = 0;
        clkDiv += cycles;
        while (clkDiv >= speedLimit) {
          clkDiv -= speedLimit;
          if (direction === 0) {
            if (ledPattern === 0b1000) {
              ledPattern = 0b0100;
              direction = 1;
            } else {
              ledPattern = (ledPattern << 1) & 0b1111;
            }
          } else {
            if (ledPattern === 0b0001) {
              ledPattern = 0b0010;
              direction = 0;
            } else {
              ledPattern = (ledPattern >> 1) & 0b1111;
            }
          }
        }
        break;

      case 2: // MODE_WELCOME
        ledPattern = 0b1111;
        clkDiv = 0;
        romDiv += cycles;
        while (romDiv >= romSpeedLimit) {
          romDiv -= romSpeedLimit;
          romAddress = (romAddress + 1) % 32;
        }
        break;

      case 3: // MODE_ALERT
        clkDiv = 0;
        romDiv = 0;
        romAddress = 0;
        ledPattern = alertFlash ? 0b1111 : 0b0000;
        break;
    }
  }

  function computeOutputs() {
    const btn0 = getBtn(0);
    const emergency = (getBtn(1) && getBtn(2) && getBtn(3)) ? 1 : 0;
    const romPage = sw[3];
    const duty = WAVEFORM_ROM[romPage][romAddress];

    let outLed = ledPattern;
    let r = 0; // intensity 0..1
    let g = 0;
    let b = 0;
    let desc = "";

    switch (currentState) {
      case 0: // MODE_HVAC
        g = 51 / 1023;
        desc = "5% Eco Green PWM (51/1024)";
        break;
      case 1: // MODE_SCANNER
        if (direction === 0) {
          b = 1;
          desc = "Solid Blue (Scanning -> LD3)";
        } else {
          r = 1;
          g = 1;
          desc = "Solid Amber/Yellow (Scanning -> LD0)";
        }
        break;
      case 2: // MODE_WELCOME
        outLed = 0b1111;
        r = duty / 1023;
        desc = romPage === 0 ? "Gamma Red Breathing (ROM P0)" : "Linear Sawtooth Red (ROM P1)";
        break;
      case 3: // MODE_ALERT
        if (alertFlash === 1) {
          outLed = 0b1111;
          r = 0;
          desc = "Anti-Phase Strobe (LEDs ON / Red OFF)";
        } else {
          outLed = 0b0000;
          r = 1;
          desc = "Anti-Phase Strobe (LEDs OFF / Red ON)";
        }
        break;
    }

    if (currentState === 0 || currentState === 1) {
      if (getBtn(1)) outLed |= 0b0010;
      if (getBtn(2)) outLed |= 0b0100;
      if (getBtn(3)) outLed |= 0b1000;
    }

    if (emergency === 1) {
      outLed = 0b0000;
      r = emergencyFlash;
      g = 0;
      b = 0;
      desc = "SAFETY INTERLOCK: Red Emergency Flash";
    }

    if (btn0 === 1) {
      outLed = 0b0000;
      r = 0;
      g = 0;
      b = 0;
      desc = "MASTER RESET ACTIVE (btn0 = 1)";
    }

    return { outLed, r, g, b, duty, romPage, emergency, btn0, desc };
  }

  function renderBoard(out) {
    for (let i = 0; i < 4; i++) {
      const isOn = (out.outLed >> i) & 1;
      ledEls[i].classList.toggle("on", Boolean(isOn));
    }

    // Visual boost for 5% green so it looks like a dim but visible physical LED
    const visR = Math.round(out.r * 255);
    const visG = out.g > 0 && out.g < 0.1 ? 68 : Math.round(out.g * 255);
    const visB = Math.round(out.b * 255);
    const maxIntensity = Math.max(out.r, out.g, out.b);

    if (maxIntensity === 0) {
      rgbCoreEl.style.backgroundColor = "#0f172a";
      rgbCoreEl.style.boxShadow = "none";
    } else {
      const glow = Math.max(0.25, maxIntensity);
      rgbCoreEl.style.backgroundColor = `rgb(${visR}, ${visG}, ${visB})`;
      rgbCoreEl.style.boxShadow = `0 0 ${14 + glow * 20}px rgba(${visR}, ${visG}, ${visB}, ${0.5 + glow * 0.45})`;
    }

    valRgbR.textContent = out.r > 0 ? (out.r < 1 ? `${Math.round(out.r * 100)}%` : "1") : "0";
    valRgbG.textContent = out.g > 0 ? (out.g < 1 ? `${Math.round(out.g * 100)}%` : "1") : "0";
    valRgbB.textContent = out.b > 0 ? "1" : "0";
    hudDescEl.textContent = out.desc;

    // State Pill
    statePillEl.className = "state-pill";
    if (out.emergency === 1) {
      statePillEl.textContent = "EMERGENCY INTERLOCK";
      statePillEl.classList.add("state-emergency");
    } else {
      statePillEl.textContent = MODES[currentState];
      statePillEl.classList.add(["state-hvac", "state-scanner", "state-welcome", "state-alert"][currentState]);
    }

    // Telemetry Registers
    regStateEl.textContent = MODES[currentState];
    regSwEl.textContent = `${sw[3]}${sw[2]}${sw[1]}${sw[0]}`;
    regLedEl.textContent = out.outLed.toString(2).padStart(4, "0");
    regDirEl.textContent = direction === 0 ? "0 (Left -> LD3)" : "1 (Right -> LD0)";
    regSpeedEl.textContent =
      currentState === 3
        ? "31,250,000 (0.25 s Alert)"
        : sw[2] === 0
        ? "62,500,000 (0.50 s Normal)"
        : "15,625,000 (0.125 s High)";
    regEmergEl.textContent = out.emergency ? "1 (INTERLOCK)" : "0 (Normal)";
    regEmergEl.style.color = out.emergency ? "#fca5a5" : "#e6edf7";
    regRomEl.textContent = `P${out.romPage} / ${String(romAddress).padStart(2, "0")}`;

    const activeDuty = currentState === 0 ? 51 : currentState === 2 ? out.duty : 0;
    const dutyPct = ((activeDuty / 1023) * 100).toFixed(1);
    regDutyEl.textContent = `${activeDuty} / 1023 (${dutyPct}%)`;
    simTimeEl.textContent = `t = ${simTimeSec.toFixed(2)} s`;

    romPageLabelEl.textContent =
      out.romPage === 0 ? "Page 0: Exponential Gamma" : "Page 1: Linear Sawtooth";

    // Sync button active states
    for (let i = 0; i <= 3; i++) {
      const btnEl = document.getElementById(`btn-${i}`);
      if (btnEl) btnEl.classList.toggle("active", getBtn(i) === 1);
    }
  }

  function drawRomChart(out) {
    const w = romCanvas.width;
    const h = romCanvas.height;
    romCtx.clearRect(0, 0, w, h);

    const padL = 36;
    const padR = 14;
    const padT = 16;
    const padB = 22;
    const plotW = w - padL - padR;
    const plotH = h - padT - padB;

    // Grid
    romCtx.strokeStyle = "rgba(148, 163, 184, 0.16)";
    romCtx.lineWidth = 1;
    for (let g = 0; g <= 4; g++) {
      const y = padT + (plotH * g) / 4;
      romCtx.beginPath();
      romCtx.moveTo(padL, y);
      romCtx.lineTo(w - padR, y);
      romCtx.stroke();
    }

    const data = WAVEFORM_ROM[out.romPage];
    const barW = plotW / 32;

    for (let i = 0; i < 32; i++) {
      const val = data[i];
      const barH = (val / 1023) * plotH;
      const x = padL + i * barW + 2;
      const y = padT + plotH - barH;
      const isActive = currentState === 2 && i === romAddress;

      romCtx.fillStyle = isActive
        ? "#f43f5e"
        : out.romPage === 0
        ? "rgba(56, 189, 248, 0.55)"
        : "rgba(245, 158, 11, 0.55)";
      romCtx.fillRect(x, y, Math.max(4, barW - 4), barH);
    }

    romCtx.fillStyle = "#94a3b8";
    romCtx.font = "11px monospace";
    romCtx.fillText("1023", 4, padT + 6);
    romCtx.fillText("0", 20, padT + plotH);
    romCtx.fillText("addr 0", padL, h - 6);
    romCtx.fillText("addr 31", w - padR - 46, h - 6);
  }

  function drawWaveform() {
    const w = waveCanvas.width;
    const h = waveCanvas.height;
    waveCtx.clearRect(0, 0, w, h);

    const channels = [
      { label: "led[3:0]", color: "#4ade80", type: "bus" },
      { label: "rgb_r", color: "#f87171", type: "analog" },
      { label: "rgb_g", color: "#34d399", type: "analog" },
      { label: "rgb_b", color: "#38bdf8", type: "bit" },
      { label: "emerg", color: "#fbbf24", type: "bit" }
    ];

    const labelW = 68;
    const rowH = h / channels.length;

    channels.forEach((ch, idx) => {
      const yTop = idx * rowH;
      const yBase = yTop + rowH - 8;
      const yHigh = yTop + 10;

      waveCtx.strokeStyle = "rgba(148, 163, 184, 0.14)";
      waveCtx.beginPath();
      waveCtx.moveTo(0, yTop + rowH);
      waveCtx.lineTo(w, yTop + rowH);
      waveCtx.stroke();

      waveCtx.fillStyle = ch.color;
      waveCtx.font = "11px monospace";
      waveCtx.fillText(ch.label, 8, yTop + rowH / 2 + 4);

      if (waveHistory.length < 2) return;

      const stepX = (w - labelW) / (MAX_SAMPLES - 1);
      waveCtx.strokeStyle = ch.color;
      waveCtx.lineWidth = 1.6;
      waveCtx.beginPath();

      for (let i = 0; i < waveHistory.length; i++) {
        const s = waveHistory[i];
        const x = labelW + i * stepX;
        let y = yBase;

        if (ch.type === "bus") {
          y = yBase - (s.led / 15) * (yBase - yHigh);
        } else if (ch.type === "analog") {
          const val = ch.label === "rgb_r" ? s.r : s.g;
          y = yBase - val * (yBase - yHigh);
        } else if (ch.label === "rgb_b") {
          y = s.b > 0.5 ? yHigh : yBase;
        } else {
          y = s.emerg ? yHigh : yBase;
        }

        if (i === 0) {
          waveCtx.moveTo(x, y);
        } else {
          waveCtx.lineTo(x, y);
        }
      }
      waveCtx.stroke();
    });
  }

  function tick(nowMs) {
    const dtSec = Math.min(0.1, (nowMs - lastFrameMs) / 1000);
    lastFrameMs = nowMs;

    if (!simPaused) {
      const scaledDt = dtSec * simSpeed;
      simTimeSec += scaledDt;
      const cycles = Math.round(scaledDt * CLK_HZ);
      stepClockCycles(cycles);
    }

    const out = computeOutputs();
    if (!simPaused) {
      waveSampleAccum += dtSec;
      if (waveSampleAccum >= 0.03) {
        waveSampleAccum = 0;
        waveHistory.push({
          led: out.outLed,
          r: out.r,
          g: out.g,
          b: out.b,
          emerg: out.emergency
        });
        if (waveHistory.length > MAX_SAMPLES) waveHistory.shift();
      }
    }

    renderBoard(out);
    drawRomChart(out);
    drawWaveform();
    requestAnimationFrame(tick);
  }

  // UI Event Wiring
  function setSwitchUI(index, val) {
    sw[index] = val ? 1 : 0;
    const el = document.querySelector(`.switch-unit[data-sw="${index}"]`);
    if (el) el.setAttribute("aria-pressed", sw[index] ? "true" : "false");
  }

  document.querySelectorAll(".switch-unit").forEach((el) => {
    el.addEventListener("click", () => {
      const idx = Number(el.dataset.sw);
      setSwitchUI(idx, sw[idx] ? 0 : 1);
    });
  });

  document.querySelectorAll(".push-btn").forEach((btnEl) => {
    const idx = Number(btnEl.dataset.btn);
    const press = () => { btnMomentary[idx] = 1; };
    const release = () => { btnMomentary[idx] = 0; };
    btnEl.addEventListener("mousedown", press);
    btnEl.addEventListener("mouseup", release);
    btnEl.addEventListener("mouseleave", release);
    btnEl.addEventListener("touchstart", (e) => { e.preventDefault(); press(); });
    btnEl.addEventListener("touchend", release);
  });

  document.querySelectorAll("[data-latch]").forEach((cb) => {
    cb.addEventListener("change", () => {
      const idx = Number(cb.dataset.latch);
      btnLatched[idx] = cb.checked ? 1 : 0;
    });
  });

  const interlockBtn = document.getElementById("interlock-btn");
  interlockBtn.addEventListener("click", () => {
    interlockForced = !interlockForced;
    interlockBtn.setAttribute("aria-pressed", interlockForced ? "true" : "false");
    interlockBtn.textContent = interlockForced
      ? "Release Safety Interlock (BTN1+2+3 Held)"
      : "Trigger Safety Interlock (Hold BTN1+2+3)";
  });

  document.querySelectorAll(".preset-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      const bits = btn.dataset.sw; // "sw3 sw2 sw1 sw0"
      setSwitchUI(3, Number(bits[0]));
      setSwitchUI(2, Number(bits[1]));
      setSwitchUI(1, Number(bits[2]));
      setSwitchUI(0, Number(bits[3]));
    });
  });

  document.getElementById("sim-speed").addEventListener("change", (e) => {
    simSpeed = Number(e.target.value);
  });

  const pauseBtn = document.getElementById("pause-btn");
  pauseBtn.addEventListener("click", () => {
    simPaused = !simPaused;
    pauseBtn.textContent = simPaused ? "Resume Clock" : "Pause Clock";
  });

  document.getElementById("clear-wave-btn").addEventListener("click", () => {
    waveHistory.length = 0;
  });

  // Keyboard shortcuts 0..3
  window.addEventListener("keydown", (e) => {
    if (e.key >= "0" && e.key <= "3") btnMomentary[Number(e.key)] = 1;
  });
  window.addEventListener("keyup", (e) => {
    if (e.key >= "0" && e.key <= "3") btnMomentary[Number(e.key)] = 0;
  });

  requestAnimationFrame(tick);
})();
