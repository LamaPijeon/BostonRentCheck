// Set to false once the backend is running
const USE_FAKE_DATA = true;
const API_URL = "http://localhost:5000/api";

const form = document.getElementById("search-form");
const searchType = document.getElementById("search-type");
const searchBox = document.getElementById("search-box");
const message = document.getElementById("message");
const results = document.getElementById("results");
const mapDiv = document.getElementById("map");

let map = null;
let markers = null;

const FLAG_TEXT = {
  repeat_heat: "3 or more heat complaints in the last 2 years",
  repeat_pests: "3 or more pest complaints in the last 2 years",
  repeat_water: "3 or more water or leak complaints in the last 2 years",
  open_violations: "Open code violations"
};

// Change the example text when switching between address and landlord
searchType.addEventListener("change", () => {
  searchBox.placeholder = searchType.value === "address" ? "124 Commonwealth Ave" : "Owner or LLC name";
});

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  search(searchType.value, searchBox.value.trim());
});

async function search(type, query) {
  message.textContent = USE_FAKE_DATA ? "Showing sample data, not real records." : "";
  results.innerHTML = "";
  mapDiv.style.display = "none";

  try {
    const data = await getData(type, query);
    if (type === "address") {
      showAddress(data);
    } else {
      showLandlord(data);
    }
  } catch (error) {
    message.textContent = "Search failed: " + error.message + ". Check that the backend is running.";
  }
}

async function getData(type, query) {
  if (USE_FAKE_DATA) {
    return type === "address" ? FAKE_ADDRESS : FAKE_LANDLORD;
  }
  const response = await fetch(`${API_URL}/${type}?q=${encodeURIComponent(query)}`);
  if (!response.ok) {
    throw new Error("server returned " + response.status);
  }
  return response.json();
}

function showAddress(data) {
  if (!data || !data.parcel) {
    message.textContent = "No building found at that address. Check the spelling and include the street number.";
    return;
  }

  const p = data.parcel;
  let html = `
    <div class="box">
      <h2>${esc(data.address)}</h2>
      <p>Owner: <a href="#" id="owner-link">${esc(p.owner_name)}</a></p>
      <p>${esc(p.land_use)}, built ${esc(p.year_built)}</p>
    </div>`;

  if (data.flags.length > 0) {
    html += `<div class="box warning"><h2>Warnings</h2><ul>`;
    for (const f of data.flags) {
      html += `<li>${esc(FLAG_TEXT[f.flag_type] || f.flag_type)} (${f.occurrences}, last on ${esc(f.last_seen)})</li>`;
    }
    html += `</ul></div>`;
  }

  html += box("Code violations",
    table(["Case", "Status", "Date", "Description"],
      data.violations.map(v => [v.case_no, v.status, v.status_date, v.description])));

  html += box("Building permits",
    table(["Permit", "Work", "Issued", "Status"],
      data.permits.map(pm => [pm.permit_number, pm.work_type, pm.issued_date, pm.status])));

  html += box("311 complaints nearby (last year)",
    table(["Category", "Complaints"],
      data.nearby_311.map(c => [c.category, c.count])));

  results.innerHTML = html;

  // Clicking the owner searches for everything they own
  document.getElementById("owner-link").addEventListener("click", (event) => {
    event.preventDefault();
    searchType.value = "landlord";
    searchBox.value = p.owner_name;
    search("landlord", p.owner_name);
  });

  showMap(data);
}

function showLandlord(data) {
  if (!data || data.groups.length === 0) {
    message.textContent = "No owners found with that name. Try part of the name, like just the LLC name.";
    return;
  }

  let html = "";
  for (const g of data.groups) {
    html += box(g.example_owner, `
      <p>Mailing address: ${esc(g.mailing_key)}</p>
      <p>${g.parcels} properties under ${g.owner_names} owner names,
         ${g.violations} violations, ${g.flagged_parcels} properties with warnings</p>
      ${table(["Property", "Violations", "Warnings"],
        g.buildings.map(b => [b.address_text, b.violations, b.flagged ? "Yes" : "No"]))}`);
  }
  results.innerHTML = html;
}

function showMap(data) {
  mapDiv.style.display = "block";

  // Create the map the first time, then reuse it
  if (!map) {
    map = L.map("map");
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      attribution: "&copy; OpenStreetMap contributors"
    }).addTo(map);
    markers = L.layerGroup().addTo(map);
  }
  map.invalidateSize();
  markers.clearLayers();

  map.setView([data.lat, data.lon], 17);
  L.marker([data.lat, data.lon]).addTo(markers).bindPopup(esc(data.address));

  for (const r of data.requests) {
    L.circleMarker([r.lat, r.lon], { radius: 6, color: "#d44" })
      .addTo(markers)
      .bindPopup(`${esc(r.type)}<br>${esc(r.opened)}`);
  }
}

// Small helpers for building HTML

function box(title, content) {
  return `<div class="box"><h2>${esc(title)}</h2>${content}</div>`;
}

function table(headers, rows) {
  if (rows.length === 0) {
    return "<p>None on record.</p>";
  }
  let html = "<table><tr>" + headers.map(h => `<th>${esc(h)}</th>`).join("") + "</tr>";
  for (const row of rows) {
    html += "<tr>" + row.map(cell => `<td>${esc(cell)}</td>`).join("") + "</tr>";
  }
  return html + "</table>";
}

// Stops names or addresses with < or & from breaking the page
function esc(text) {
  return String(text ?? "").replace(/[&<>"]/g, c =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
}
