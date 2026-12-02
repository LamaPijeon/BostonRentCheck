// The report for a landlord: every owner group that matches the search

function showLandlord(data) {
  if (data.groups.length === 0) {
    showWorstList();
    message.textContent = "No owners found with that name. Try part of the name, like just the LLC name.";
    return;
  }

  let html = "";
  for (const g of data.groups) {
    let rows = "";
    for (const b of g.buildings) {
      rows += `<tr>
        <td><a href="#" class="addr-link" data-address="${esc(b.address_text)}">${esc(b.address_text)}</a></td>
        <td>${b.violations}</td>
        <td>${b.flagged ? "Yes" : "No"}</td>
      </tr>`;
    }

    html += box(g.example_owner, `
      <p>Mailing address: ${esc(g.mailing_key)}</p>
      <p>${g.parcels} properties under ${g.owner_names} owner names,
         ${g.violations} violations, ${g.flagged_parcels} properties with warnings</p>
      <table><tr><th>Property</th><th>Violations</th><th>Warnings</th></tr>${rows}</table>`);
  }
  showResults(html);
}
