"use strict";

const STORAGE_KEY = "techbook-enrollments";

const SERVICES = [
  { name: "Linux Course", icon: "🐧", desc: "Commands, users, permissions & shell basics", price: "$49" },
  { name: "Windows Server Administration", icon: "🪟", desc: "Active Directory, DNS, DHCP & Group Policy", price: "$59" },
  { name: "Network Fundamentals", icon: "🌐", desc: "IP addressing, routing, switching & troubleshooting", price: "$45" },
  { name: "Security Basics", icon: "🛡️", desc: "Threats, access control & safe practices", price: "$55" },
  { name: "Cloud Computing", icon: "☁️", desc: "AWS core services, IAM, VPC & cost basics", price: "$69" },
];

const SLOTS = ["09:00", "10:00", "11:00", "12:00", "13:00", "14:00", "15:00"];

const state = { service: null, date: "", time: null };

const serviceGrid = document.getElementById("service-grid");
const slotGrid = document.getElementById("slot-grid");
const dateInput = document.getElementById("date");
const nameInput = document.getElementById("name");
const summary = document.getElementById("summary");
const confirmBtn = document.getElementById("confirm-btn");
const message = document.getElementById("message");
const bookingList = document.getElementById("booking-list");
const emptyState = document.getElementById("empty-state");
const statTotal = document.getElementById("stat-total");
const toast = document.getElementById("toast");
const stepEls = document.querySelectorAll(".step");

dateInput.min = new Date().toISOString().split("T")[0];

function loadBookings() {
  try {
    return JSON.parse(localStorage.getItem(STORAGE_KEY)) || [];
  } catch {
    return [];
  }
}

function saveBookings(bookings) {
  localStorage.setItem(STORAGE_KEY, JSON.stringify(bookings));
}

function showToast(text) {
  toast.textContent = text;
  toast.classList.add("show");
  setTimeout(() => toast.classList.remove("show"), 3200);
}

function showMessage(text, type) {
  message.textContent = text;
  message.className = `message ${type}`;
}

function slotTaken(service, date, time) {
  return loadBookings().some(
    (b) => b.service === service && b.date === date && b.time === time
  );
}

function renderServices() {
  serviceGrid.innerHTML = "";
  for (const service of SERVICES) {
    const card = document.createElement("button");
    card.type = "button";
    card.className = "service-card" + (state.service === service.name ? " selected" : "");
    card.innerHTML = `
      <span class="service-icon">${service.icon}</span>
      <span class="service-name">${service.name}</span>
      <span class="service-desc">${service.desc}</span>
      <span class="service-price">${service.price}</span>`;
    card.addEventListener("click", () => {
      state.service = service.name;
      renderServices();
      renderSlots();
      updateSummary();
    });
    serviceGrid.appendChild(card);
  }
}

function renderSlots() {
  slotGrid.innerHTML = "";
  for (const slot of SLOTS) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "slot" + (state.time === slot ? " selected" : "");
    btn.textContent = slot;
    btn.disabled = Boolean(state.service && state.date && slotTaken(state.service, state.date, slot));
    if (btn.disabled && state.time === slot) state.time = null;
    btn.addEventListener("click", () => {
      state.time = slot;
      renderSlots();
      updateSummary();
    });
    slotGrid.appendChild(btn);
  }
}

function updateSteps() {
  const done = [Boolean(state.service), Boolean(state.date && state.time), Boolean(nameInput.value.trim())];
  stepEls.forEach((el, i) => {
    el.classList.toggle("done", done[i]);
    el.classList.toggle("active", !done[i] && done.slice(0, i).every(Boolean));
  });
}

function updateSummary() {
  const name = nameInput.value.trim();
  const ready = state.service && state.date && state.time && name;
  confirmBtn.disabled = !ready;

  if (state.service && state.date && state.time) {
    const price = SERVICES.find((s) => s.name === state.service).price;
    summary.textContent = `${state.service} · ${state.date} at ${state.time} · ${price}${name ? ` · for ${name}` : " · add your name to confirm"}`;
    summary.classList.add("ready");
  } else {
    summary.textContent = "Select a course and a session to see your summary.";
    summary.classList.remove("ready");
  }
  updateSteps();
}

function renderBookings() {
  const bookings = loadBookings()
    .slice()
    .sort((a, b) => `${a.date} ${a.time}`.localeCompare(`${b.date} ${b.time}`));

  statTotal.textContent = bookings.length;
  bookingList.innerHTML = "";
  emptyState.style.display = bookings.length ? "none" : "block";

  for (const booking of bookings) {
    const icon = (SERVICES.find((s) => s.name === booking.service) || {}).icon || "📌";
    const item = document.createElement("li");
    item.className = "booking-item";

    const main = document.createElement("div");
    main.className = "booking-main";

    const service = document.createElement("span");
    service.className = "booking-service";
    service.textContent = `${icon} ${booking.service}`;

    const meta = document.createElement("span");
    meta.className = "booking-meta";
    meta.textContent = `${booking.date} · ${booking.time} · ${booking.name}`;

    main.append(service, meta);

    const cancel = document.createElement("button");
    cancel.type = "button";
    cancel.className = "btn-cancel";
    cancel.textContent = "Cancel";
    cancel.addEventListener("click", () => {
      saveBookings(loadBookings().filter((b) => b.id !== booking.id));
      renderBookings();
      renderSlots();
      showToast("Enrollment cancelled.");
    });

    item.append(main, cancel);
    bookingList.appendChild(item);
  }
}

dateInput.addEventListener("change", () => {
  state.date = dateInput.value;
  renderSlots();
  updateSummary();
});

nameInput.addEventListener("input", updateSummary);

confirmBtn.addEventListener("click", () => {
  const name = nameInput.value.trim();
  if (!state.service || !state.date || !state.time || !name) {
    showMessage("Please complete all steps before confirming enrollment.", "error");
    return;
  }
  if (slotTaken(state.service, state.date, state.time)) {
    showMessage("That session is full. Please choose another time.", "error");
    renderSlots();
    return;
  }

  const bookings = loadBookings();
  bookings.push({
    id: Date.now().toString(),
    service: state.service,
    date: state.date,
    time: state.time,
    name,
  });
  saveBookings(bookings);

  showMessage(`Enrollment confirmed: ${state.service} on ${state.date} at ${state.time}.`, "success");
  showToast(`✅ ${state.service} enrolled on ${state.date} at ${state.time}`);

  state.time = null;
  renderBookings();
  renderSlots();
  updateSummary();
});

renderServices();
renderSlots();
renderBookings();
updateSummary();
