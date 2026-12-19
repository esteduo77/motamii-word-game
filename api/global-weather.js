export const config = { maxDuration: 60 };

export default async function handler(req, res) {
  if (req.method !== "GET") {
    res.setHeader("Allow", "GET");
    return res.status(405).json({ error: "Method not allowed" });
  }

  const stations = [
    [49.2827,-123.1207],[19.4326,-99.1332],[-15.7939,-47.8828],
    [51.5072,-0.1276],[30.0444,31.2357],[-1.2921,36.8219],
    [28.6139,77.2090],[39.9042,116.4074],[35.6762,139.6503],
    [-6.2088,106.8456],[-33.8683,151.2093],[-36.8509,174.7645]
  ];

  // Au plus deux attentes de 20 s au total, pour rester sous la durée maximale de la fonction (60 s).
  let rateLimitWaitsLeft = 2;
  try {
    const currentFields = "temperature_2m,relative_humidity_2m,precipitation,weather_code,wind_speed_10m,wind_direction_10m,cloud_cover,pressure_msl";
    async function fetchLocations(locations) {
      const params = new URLSearchParams({
        latitude: locations.map(p => p[0]).join(","),
        longitude: locations.map(p => p[1]).join(","),
        current: currentFields,
        wind_speed_unit: "kmh",
        timezone: "UTC",
        cell_selection: "nearest"
      });
      let upstream;
      // Open-Meteo limite le nombre d'appels par minute (HTTP 429) : on attend puis on réessaie une fois.
      for (;;) {
        upstream = await fetch("https://api.open-meteo.com/v1/forecast", {
          method: "POST",
          headers: { "Accept": "application/json", "Content-Type": "application/x-www-form-urlencoded" },
          body: params.toString()
        });
        if (upstream.status !== 429 || rateLimitWaitsLeft-- <= 0) break;
        await new Promise(resolve => setTimeout(resolve, 20000));
      }
      if (!upstream.ok) {
        const detail = await upstream.text();
        throw new Error("Open-Meteo HTTP " + upstream.status + ": " + detail.slice(0,180));
      }
      const data = await upstream.json();
      const records = Array.isArray(data) ? data : [data];
      if (records.length !== locations.length || records.some(item => !item || !item.current)) {
        throw new Error("Réponse météo incomplète (" + records.length + "/" + locations.length + ")");
      }
      return records.map(item => item.current);
    }

    // Grille mondiale à 5° : 72 longitudes × 36 latitudes (2 592 points).
    // Cette résolution réduit fortement les appels au fournisseur tout en gardant une carte globale interpolée.
    const step = 5, latitudes = [], longitudes = [];
    for (let lat = -87.5; lat <= 87.5; lat += step) latitudes.push(Number(lat.toFixed(1)));
    for (let lon = -177.5; lon <= 177.5; lon += step) longitudes.push(Number(lon.toFixed(1)));
    const gridLocations = [];
    for (const lat of latitudes) for (const lon of longitudes) gridLocations.push([lat, lon]);

    const gridBatches = [];
    for (let i = 0; i < gridLocations.length; i += 900) {
      gridBatches.push(gridLocations.slice(i, i + 900));
    }
    // Appels en série (et non en parallèle) : un seul appel à la fois évite de dépasser la limite par minute.
    // Les observations des villes sont lues d'abord ; une erreur est ainsi toujours interceptée par le catch.
    const stationWeather = await fetchLocations(stations);
    const gridResults = [];
    for (const batch of gridBatches) gridResults.push(await fetchLocations(batch));
    const grid = gridResults.flat();
    // Le CDN garde la grille 1 h et peut la servir périmée jusqu'à 24 h pendant qu'elle se renouvelle en arrière-plan.
    res.setHeader("Cache-Control", "s-maxage=3600, stale-while-revalidate=86400");
    return res.status(200).json({
      source: "Open-Meteo · modèles météorologiques mondiaux",
      resolutionDegrees: step,
      updatedAt: new Date().toISOString(),
      latitudes,
      longitudes,
      stations: stationWeather.map(current => ({ current })),
      grid
    });
  } catch (error) {
    return res.status(502).json({ error: "Relais météo mondial indisponible", detail: String(error).slice(0,300) });
  }
}
