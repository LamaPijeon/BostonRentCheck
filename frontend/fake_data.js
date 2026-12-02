// Made-up sample data in the same shape the backend sends back.
// The page uses it when you open index.html straight from the folder.
// None of this is real.

const FAKE_ADDRESS = {
  address: "124 Commonwealth Ave",
  lat: 42.3512,
  lon: -71.0813,
  parcel: {
    pid: "0000000000",
    owner_name: "EXAMPLE PROPERTIES LLC",
    land_use: "Residential condo",
    year_built: 1890
  },
  flags: [
    { flag_type: "repeat_heat", occurrences: 4, last_seen: "2026-02-11" },
    { flag_type: "open_violations", occurrences: 1, last_seen: "2026-03-02" }
  ],
  violations: [
    { case_no: "V000001", status: "Open", status_date: "2026-03-02", description: "Failure to provide heat" },
    { case_no: "V000002", status: "Closed", status_date: "2025-08-19", description: "Unsafe and dangerous" }
  ],
  permits: [
    { permit_number: "A000001", work_type: "Plumbing", issued_date: "2025-06-10", status: "Closed" }
  ],
  recent_311: [
    { category: "heat", category_total: 9, building_total: 2, at_building: 1, type: "Heat - Excessive Insufficient", status: "Closed", opened: "2026-02-11", days_to_close: 2, address_text: "124 Commonwealth Ave" },
    { category: "heat", category_total: 9, building_total: 2, at_building: 1, type: "Heat - Excessive Insufficient", status: "Closed", opened: "2026-01-09", days_to_close: 5, address_text: "124 Commonwealth Ave" },
    { category: "heat", category_total: 9, building_total: 2, at_building: 0, type: "Heat - Excessive Insufficient", status: "Closed", opened: "2026-01-30", days_to_close: 1, address_text: "130 Commonwealth Ave" },
    { category: "pests", category_total: 12, building_total: 1, at_building: 1, type: "Rodent Activity", status: "Closed", opened: "2026-01-04", days_to_close: 9, address_text: "124 Commonwealth Ave" },
    { category: "pests", category_total: 12, building_total: 1, at_building: 0, type: "Pest Infestation - Residential", status: "Open", opened: "2026-02-14", days_to_close: null, address_text: "118 Commonwealth Ave" },
    { category: "trash", category_total: 37, building_total: 0, at_building: 0, type: "Missed Trash", status: "Closed", opened: "2026-02-20", days_to_close: 1, address_text: "120 Commonwealth Ave" },
    { category: "trash", category_total: 37, building_total: 0, at_building: 0, type: "Improper Storage of Trash", status: "Open", opened: "2026-02-02", days_to_close: null, address_text: "130 Commonwealth Ave" }
  ],
  requests: [
    { type: "Rodent Activity", opened: "2026-01-04", lat: 42.3515, lon: -71.0805 },
    { type: "Missed Trash", opened: "2025-12-15", lat: 42.3508, lon: -71.0822 },
    { type: "Heat - Excessive Insufficient", opened: "2026-02-11", lat: 42.3512, lon: -71.0813 }
  ]
};

const FAKE_LANDLORD = {
  groups: [
    {
      owner_group_id: 1,
      example_owner: "EXAMPLE PROPERTIES LLC",
      mailing_key: "100 SAMPLE ST 02116",
      owner_names: 3,
      parcels: 4,
      violations: 6,
      flagged_parcels: 2,
      buildings: [
        { pid: "0000000000", address_text: "124 Commonwealth Ave", violations: 2, flagged: true },
        { pid: "0000000001", address_text: "15 Sample St", violations: 3, flagged: true },
        { pid: "0000000002", address_text: "200 Example Ave", violations: 1, flagged: false },
        { pid: "0000000003", address_text: "9 Placeholder Pl", violations: 0, flagged: false }
      ]
    }
  ]
};

// Buildings in the current map view, for GET /api/map, worst first
const FAKE_MAP = {
  buildings: [
    { pid: "0000000000", address: "124 Commonwealth Ave", lat: 42.3512, lon: -71.0813, violations: 2, flags: 2 },
    { pid: "0000000001", address: "15 Sample St", lat: 42.3498, lon: -71.0790, violations: 3, flags: 1 },
    { pid: "0000000005", address: "77 Mock Ave", lat: 42.3530, lon: -71.0795, violations: 4, flags: 0 },
    { pid: "0000000002", address: "200 Example Ave", lat: 42.3521, lon: -71.0841, violations: 1, flags: 0 },
    { pid: "0000000003", address: "9 Placeholder Pl", lat: 42.3489, lon: -71.0832, violations: 0, flags: 0 },
    { pid: "0000000004", address: "41 Demo St", lat: 42.3507, lon: -71.0770, violations: 0, flags: 0 }
  ]
};
