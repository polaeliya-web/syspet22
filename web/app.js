// =====================================================================
// SysPet web page: polls the files written by the collector, brain and
// guard dog (served under data/) and draws the pet.
// =====================================================================
const POLL_MS = 2000;            // how often we read state.json
const HISTORY_BYTES = 30000;     // only the tail of history.csv is downloaded

const $ = (id) => document.getElementById(id);
let lastMood = null;
let soundOn = false;

// Read a file without the browser cache. With tailBytes, ask only for the end of the file.
async function getText(path, tailBytes) {
  const headers = tailBytes ? { Range: `bytes=-${tailBytes}` } : {};
  const res = await fetch(`data/${path}?t=${Date.now()}`, { cache: "no-store", headers });
  if (!res.ok && res.status !== 206) throw new Error(`${path}: ${res.status}`);
  return res.text();
}

function drawPet(mood) {
  const face = CREATURE.faces[mood] || CREATURE.faces.happy;
  const extra = CREATURE.extras[mood] || "";
  const lines = CREATURE.body.map((l) => l.replace("{FACE}", face));
  const faceLine = CREATURE.body.findIndex((l) => l.includes("{FACE}"));
  if (extra) lines[faceLine] = lines[faceLine].trimEnd() + " " + extra;
  $("pet").textContent = lines.join("\n");
  $("mood-label").textContent = mood;
}

function setMeter(id, pct) { $(id).style.width = Math.max(0, Math.min(100, pct)) + "%"; }

// a short "boop" when the mood changes (bonus)
function beep(mood) {
  if (!soundOn) return;
  const ctx = new (window.AudioContext || window.webkitAudioContext)();
  const osc = ctx.createOscillator();
  const tones = { happy: 660, sleeping: 220, worried: 440, tired: 330, hungry: 392, feverish: 880, scared: 990 };
  osc.frequency.value = tones[mood] || 500;
  osc.connect(ctx.destination);
  osc.start();
  osc.stop(ctx.currentTime + 0.25);
}

// the pet reacts to the time of day (bonus)
function timeOfDay() {
  const h = new Date().getHours();
  document.body.classList.toggle("night", h >= 20 || h < 6);
  const g = h < 6 ? "Up so late? I am a night owl too." :
            h < 12 ? "Good morning!" : h < 18 ? "Good afternoon!" : "Good evening!";
  $("greeting").textContent = `${g} I am ${CREATURE.species}.`;
}

async function updateState() {
  try {
    const s = JSON.parse(await getText("state.json"));
    document.body.className = document.body.className.replace(/mood-\w+/, "mood-" + s.mood);
    drawPet(s.mood);
    $("sentence").textContent = (CREATURE.sentences[s.mood] || "").replace("{reason}", s.reason);
    $("habit").textContent = CREATURE.habit(s) || "";
    $("host").textContent = "host: " + s.host;
    $("n-cpu").textContent = s.cpu.toFixed(1) + " %";
    $("n-mem").textContent = s.mem.toFixed(1) + " %";
    $("n-disk").textContent = s.disk_free.toFixed(1) + " %";
    $("n-load").textContent = `${s.load1} (${s.load_per_core}/core)`;
    $("n-temp").textContent = s.temp === "NA" ? "no sensor" : s.temp + " °C";
    $("n-net").textContent = `${s.rx_kbs} / ${s.tx_kbs} KB/s`;
    $("n-zomb").textContent = s.zombies;
    $("n-time").textContent = s.time;
    setMeter("m-cpu", s.cpu); setMeter("m-mem", s.mem); setMeter("m-disk", s.disk_free);
    const age = Date.now() / 1000 - s.ts;
    $("stale").hidden = age < s.interval * 3 + 5;
    if (lastMood !== null && lastMood !== s.mood) beep(s.mood);
    lastMood = s.mood;
  } catch (e) {
    $("sentence").textContent = "I can't feel anything yet (" + e.message + ")";
  }
}

async function updateAlerts() {
  try {
    const lines = (await getText("alerts.log", 4000)).trim().split("\n").filter((l) => l.includes("|"));
    const last5 = lines.slice(-5).reverse();
    $("alerts").innerHTML = "";
    if (!last5.length) { $("alerts").innerHTML = "<li>no alerts yet</li>"; return; }
    for (const l of last5) {
      const [, time, level, src, msg] = l.split("|");
      const li = document.createElement("li");
      li.className = level;
      li.textContent = `${time}  [${src}] ${msg}`;
      $("alerts").appendChild(li);
    }
  } catch (e) { /* no alerts file yet */ }
}

async function updatePrediction() {
  try {
    const p = JSON.parse(await getText("prediction.json"));
    $("prediction").textContent = (p.worried === 1 ? "WORRIED: " : "Calm: ") + p.reason;
  } catch (e) { /* the brain has not spoken yet */ }
}

async function updateChart() {
  try {
    const text = await getText("history.csv", HISTORY_BYTES);
    const rows = text.trim().split("\n").slice(1)                 // 1st line may be cut
      .map((l) => l.split(",")).filter((r) => r.length >= 11 && !isNaN(+r[0]));
    const pts = rows.slice(-180);
    const c = $("chart"), ctx = c.getContext("2d");
    ctx.clearRect(0, 0, c.width, c.height);
    ctx.strokeStyle = "rgba(128,128,128,.25)";
    for (let p = 0; p <= 100; p += 25) {
      const y = c.height - 10 - (p / 100) * (c.height - 20);
      ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(c.width, y); ctx.stroke();
    }
    const line = (col, color) => {
      ctx.strokeStyle = color; ctx.lineWidth = 2; ctx.beginPath();
      pts.forEach((r, i) => {
        const x = (i / Math.max(1, pts.length - 1)) * c.width;
        const y = c.height - 10 - (+r[col] / 100) * (c.height - 20);
        i ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
      });
      ctx.stroke();
    };
    line(2, "#b5521b");  // cpu_pct (terracotta)
    line(4, "#1f4fa0");  // mem_pct (lapis)
  } catch (e) { /* no history yet */ }
}

$("pet-name").textContent = CREATURE.name;
document.title = `SysPet: ${CREATURE.name}`;
$("sound-btn").onclick = () => {
  soundOn = !soundOn;
  $("sound-btn").textContent = "Sound: " + (soundOn ? "on" : "off");
};

function tick() { updateState(); updateAlerts(); updatePrediction(); timeOfDay(); }
tick(); updateChart();
setInterval(tick, POLL_MS);
setInterval(updateChart, 10000);
