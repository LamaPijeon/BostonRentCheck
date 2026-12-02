// The report for one building: warnings, violations, permits and 311

const FLAG_TEXT = {
  repeat_heat: "3 or more heat complaints in the last 2 years",
  repeat_pests: "3 or more pest complaints in the last 2 years",
  repeat_water: "3 or more water or leak complaints in the last 2 years",
  open_violations: "Open code violations"
};

function showAddress(data) {
  if (data.parcel === null) {
    showWorstList();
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
    html += '<div class="box warning"><h2>Warnings</h2><ul>';
    for (const f of data.flags) {
      const text = FLAG_TEXT[f.flag_type] || f.flag_type;
      html += `<li>${esc(text)} (${f.occurrences}, last on ${esc(f.last_seen)})</li>`;
    }
    html += "</ul></div>";
  }

  const violationRows = [];
  for (const v of data.violations) {
    violationRows.push([v.case_no, v.status, v.status_date, v.description]);
  }
  html += box("Code violations", table(["Case", "Status", "Date", "Description"], violationRows));

  const permitRows = [];
  for (const pm of data.permits) {
    permitRows.push([pm.permit_number, pm.work_type, pm.issued_date, pm.status]);
  }
  html += box("Building permits", table(["Permit", "Work", "Issued", "Status"], permitRows));

  html += box("311 complaints (last year)", complaints311(data.recent_311));

  showResults(html);

  // Clicking the owner shows everything they own
  document.getElementById("owner-link").addEventListener("click", (event) => {
    event.preventDefault();
    searchType.value = "landlord";
    searchBox.value = p.owner_name;
    search("landlord", p.owner_name);
  });

  // Move the map to the building and show the 311 calls around it
  map.setView([data.lat, data.lon], 17);
  L.marker([data.lat, data.lon]).addTo(searchDots).bindPopup(esc(data.address)).openPopup();
  for (const r of data.requests) {
    L.circleMarker([r.lat, r.lon], { radius: 4, color: "#55a" })
      .addTo(searchDots)
      .bindPopup("311: " + esc(r.type) + "<br>" + esc(r.opened));
  }
}

// The rows come sorted by category, with this building first, so we
// start a new small table every time the category changes
function complaints311(rows) {
  if (rows.length === 0) {
    return "<p>None on record.</p>";
  }

  let html = "";
  let category = null;

  for (const r of rows) {
    if (r.category !== category) {
      if (category !== null) {
        html += "</table>";
      }
      category = r.category;
      html += `<h3>${esc(category)} (${r.building_total} at this building, ${r.category_total} in the area)</h3>`;
      html += "<table><tr><th>Date</th><th>Type</th><th>Where</th><th>Fixed in</th></tr>";
    }

    let where = esc(r.address_text);
    let rowClass = "";
    if (r.at_building === 1) {
      where = "<strong>This building</strong>";
      rowClass = "here";
    }

    let fixed = "still open";
    if (r.days_to_close !== null) {
      fixed = r.days_to_close + " days";
    }

    html += `<tr class="${rowClass}"><td>${esc(r.opened)}</td><td>${esc(r.type)}</td><td>${where}</td><td>${fixed}</td></tr>`;
  }

  return html + "</table>";
}
