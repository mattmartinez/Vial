"use strict";

const $ = selector => document.querySelector(selector);
const rack = $("#rack");
const details = $("#details");
const footer = $("footer");
const dialog = $("dialog");
const message = $("#message");
const dot = '<i class="signal"></i>';
$("h1").insertAdjacentHTML("afterbegin", logo);

let profiles = [];
let selected = "";
let revealSelection = false;
let pending = null;
let queued = null;
let timer;
let visible = true;

function escapeText(value) {
  return String(value).replaceAll("&", "&amp;").replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;").replaceAll('"', "&quot;");
}

function notice(text, error = false) {
  message.textContent = text;
  message.classList.toggle("error", error);
  if (error) {
    const dismiss = document.createElement("button");
    dismiss.textContent = "Dismiss";
    dismiss.onclick = () => notice("");
    message.prepend(dismiss);
  }
}

function percent(value, max) {
  return Math.max(0, Math.min(100, Math.round(100 * value / Math.max(1, max))));
}

function stat(label, value, max, {sampled, cpu}) {
  const size = n => Math.round(n / 102.4) / 10;
  const display = label === "CPU" ? `${value}%` : `${size(value)} / ${size(max)} GiB`;
  return `<div class="stat"><span>${label}</span>
    <div class="bar"><div style="width:${sampled ? percent(value, max) : 0}%"><i data-stream="${label}" data-cpu="${Number(cpu)}"></i></div></div>
    <b>${sampled ? escapeText(display) : "—"}</b></div>`;
}

function service(c, index) {
  const running = c.state === "running";
  const action = running ? "stop" : "start";
  const ports = Array.from(c.ports.matchAll(/:(\d+(?:-\d+)?)->/g), match => ":" + match[1]);
  const published = [...new Set(ports)].join(", ") || "—";
  const usage = running ? `${Number(c.cpu)}% CPU · ${Number(c.used)} MiB` : escapeText(c.state);
  return `<div class="service ${running ? "" : "off"}">${dot}
    <strong title="${escapeText(c.name)} · ${escapeText(c.state)}">${escapeText(c.name)}</strong>
    <div class="vein" title="${usage}">${running ? `<div><i data-stream="${escapeText(c.id)}" data-cpu="${Number(c.cpu)}"></i></div>` : ""}</div>
    <code title="${escapeText(c.ports)}">${published}</code>
    <button id="container-${index}" data-action="container-${action}" data-index="${index}"
      aria-label="${action} ${escapeText(c.name)}" title="${action} ${escapeText(c.name)}">${icon(action)}</button></div>`;
}

function profileDetails(p) {
  const on = p.state === "Running";
  return `<div class="meta"><strong title="${escapeText(p.name)}">${escapeText(p.name)}</strong>
    <small>${Number(p.cores)} CPUs · ${p.memory / 1024} GiB · ${escapeText(p.arch)}</small></div>
    ${stat("CPU", p.cpu, 100, p)}
    ${stat("Memory", p.used, p.memory, p)}
    ${stat("Disk", p.storage, p.disk, p)}
    ${p.warning ? `<div class="warning">${escapeText(p.warning)}</div>` : ""}
    <div class="heading">Containers (${p.containers.length})<span>Port</span></div>
    ${p.containers.map(service).join("") || `<small>${on ? (p.warning ? "Waiting for Docker…" : "No containers yet.") : "Start the profile to see its containers."}</small>`}`;
}

function controls(p) {
  const on = p.state === "Running";
  const action = on ? "stop" : "start";
  const disabled = on ? "" : "disabled";
  return `<div class="controls">
    <button id="ssh" data-action="ssh" ${disabled}>${icon("terminal")} SSH</button>
    <button id="restart" aria-label="Restart" title="Restart" data-action="restart" ${disabled}>${icon("reset")}</button>
    <button id="power" class="primary" data-action="${action}">${icon(action)} ${on ? "Stop" : "Start"}</button></div>`;
}

function render() {
  const focus = document.activeElement.id;
  const scroll = [rack.scrollLeft, rack.scrollTop];
  const count = profiles.filter(p => p.state === "Running").length;
  const total = `${profiles.length} profile${profiles.length === 1 ? "" : "s"}`;
  $("#count").innerHTML = `<span class="${count ? "" : "off"}">${dot}</span><b>${count} running</b><i>/</i>${total}`;
  const current = profiles.find(p => p.name === selected) || profiles[0];
  selected = current?.name || "";
  const many = profiles.length > 3;
  rack.classList.toggle("many", many);
  rack.innerHTML = profiles.map((p, i) => {
    const label = p.sampled ? percent(p.used, p.memory) + "% RAM" : p.state;
    return `<button class="bottle ${p.state === "Running" ? "" : "off"}" id="vm-${escapeText(p.name)}"
      aria-pressed="${p.name === selected}" title="${escapeText(p.name)} · ${escapeText(label)}" data-profile="${i}">
      ${jar(p, i, many ? 1 : 2)}<span>${dot}<strong>${escapeText(p.name)}</strong></span><small>${escapeText(label)}</small></button>`;
  }).join("");
  [rack.scrollLeft, rack.scrollTop] = scroll;
  if (revealSelection) {
    rack.querySelector('[aria-pressed="true"]')?.scrollIntoView({block: "nearest", inline: "nearest"});
    revealSelection = false;
  }
  details.innerHTML = current ? profileDetails(current) :
    `<div class="empty">${jar({}, 0)}<h2>No profiles yet</h2><small>Create a Linux VM to run Docker locally.</small></div>`;
  footer.innerHTML = current ? controls(current) :
    `<div class="controls"><button id="first" class="primary">${icon("plus")} New profile</button></div>`;
  if (focus && !dialog.open) document.getElementById(focus)?.focus({preventScroll: true});
  pour(profiles);
}

function send(args) {
  clearTimeout(timer);
  pending = args;
  window.webkit.messageHandlers.vial.postMessage(JSON.stringify(args));
}

function refresh() {
  if (visible && !pending && !dialog.open) send(["snapshot"]);
}

function busy(state) {
  $("#new").disabled = state;
  $("main").inert = state;
  footer.inert = state;
}

function act(args) {
  busy(true);
  const labels = {
    create: "Creating", start: "Starting", stop: "Stopping", restart: "Restarting",
    ssh: "Opening SSH for", "container-start": "Starting a container in",
    "container-stop": "Stopping a container in"
  };
  notice(`${labels[args[0]]} ${args[1]}…`);
  if (pending) queued = args;
  else send(args);
}

// WebKit delivers one reply per request. A click during polling takes priority.
window.receive = (output, error) => {
  const [action, name] = pending;
  pending = null;
  if (queued) {
    const next = queued;
    queued = null;
    send(next);
    return;
  }
  if (action === "snapshot") {
    if (!error) {
      try {
        profiles = JSON.parse(output);
        if (profiles.length > 3) profiles.sort((a, b) => (b.state === "Running") - (a.state === "Running"));
        render();
        if (!message.classList.contains("error") || message.dataset.poll) notice("");
      } catch {
        error = "Could not read Vial’s profile list.";
      }
    }
    if (error) {
      notice(error, true);
      message.dataset.poll = "failed";
    } else delete message.dataset.poll;
    busy(false);
    timer = setTimeout(refresh, 4000);
  } else {
    if (!error && ["create", "start", "stop"].includes(action)) {
      selected = name;
      revealSelection = true;
    }
    if (error) notice(error, true);
    refresh();
  }
};

window.setVisible = state => {
  visible = state;
  if (state) {
    pour(profiles);
    refresh();
  }
  else clearTimeout(timer);
};

function create() {
  $("form").reset();
  $("#profile").value = profiles.length ? "" : "default";
  $("#profile").setCustomValidity("");
  dialog.showModal();
}

$("#new").innerHTML = icon("plus");
$("#new").onclick = create;
$("#close").innerHTML = icon("cross");
$("#close").onclick = () => window.webkit.messageHandlers.vial.postMessage('["close"]');
$("#cancel").onclick = () => dialog.close();
dialog.onclose = () => { if (!pending) refresh(); };
$("#profile").oninput = event => event.target.setCustomValidity("");
$("form").onsubmit = event => {
  event.preventDefault();
  const name = $("#profile").value;
  if (profiles.some(p => p.name === name)) {
    $("#profile").setCustomValidity("That profile already exists.");
    $("#profile").reportValidity();
    return;
  }
  act(["create", name, $("#cores").value, $("#memory").value, $("#disk").value]);
  dialog.close();
};

rack.onclick = event => {
  const button = event.target.closest("button");
  if (!button) return;
  selected = profiles[button.dataset.profile].name;
  revealSelection = true;
  render();
};
details.onclick = footer.onclick = event => {
  const button = event.target.closest("button");
  if (!button) return;
  if (button.id === "first") return create();
  const {action, index} = button.dataset;
  const args = [action, selected];
  if (index !== undefined) args.push(profiles.find(p => p.name === selected).containers[index].id);
  act(args);
};
refresh();
