# Café data

`cebu-cafes-osm.csv` lists named cafés (`amenity=cafe`) in Metro Cebu: Cebu City, Mandaue, Lapu-Lapu and Talisay. It's in the admin CSV import format and is made by `scripts/osm-cafes.mjs fetch`.

The data is © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), available under the [Open Database License](https://opendatacommons.org/licenses/odbl/). Anywhere the app shows these cafés, it must credit "© OpenStreetMap contributors". If you share a changed copy of the file, it stays under the ODbL.

Before relying on a café, check it. OpenStreetMap can be out of date, and most entries have no opening hours, Wi-Fi details or photos. Admins can fix and verify cafés in the app.

## Extra cafés

`cebu-cafes-extra.csv` holds active cafés that aren't on OpenStreetMap yet. It uses the same format, and its IDs start with `kq-`. Load it with `node scripts/osm-cafes.mjs import --emulator --extra`, which imports only this file and never touches the OpenStreetMap rows. A re-fetch doesn't overwrite it.

The current rows are the Bo's Coffee, Starbucks and The Coffee Bean & Tea Leaf branches in SM Seaside City. They come from public listings: SM Supermalls' store directory and the branches' Google listings. The pin is the mall's centre, so check-in uses the largest radius (100 m). Amenities, full weekly hours and photos weren't confirmed, so those fields are blank and `verified` is false. An admin should fill them in after checking.
