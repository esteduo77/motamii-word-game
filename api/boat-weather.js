export const config = { maxDuration: 15 };

// Météo réelle à la position du bateau du joueur (l'île qui navigue).
// Appel same-origin : le serveur contacte Open-Meteo, ce qui évite les blocages CORS/réseau
// sur iPad et permet de mettre les réponses en cache pour tous les joueurs d'une même zone.
export default async function handler(req, res) {
  if (req.method !== "GET") {
    res.setHeader("Allow", "GET");
    return res.status(405).json({ error: "Method not allowed" });
  }

  const latitude = Number(req.query.latitude);
  const longitude = Number(req.query.longitude);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude) ||
      latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return res.status(400).json({ error: "Coordonnées invalides" });
  }

  // Arrondi à 0,5° (≈ 55 km) : proche de la résolution des modèles et favorable au cache.
  const lat = Math.round(latitude * 2) / 2;
  const lon = Math.round(longitude * 2) / 2;

  try {
    const params = new URLSearchParams({
      latitude: String(lat),
      longitude: String(lon),
      current: "temperature_2m,apparent_temperature,relative_humidity_2m,precipitation,weather_code,wind_speed_10m,wind_direction_10m,cloud_cover,pressure_msl",
      wind_speed_unit: "kmh",
      timezone: "UTC"
    });
    const upstream = await fetch("https://api.open-meteo.com/v1/forecast?" + params.toString(), {
      headers: { Accept: "application/json" },
      signal: AbortSignal.timeout(8000)
    });
    if (!upstream.ok) {
      const detail = await upstream.text();
      throw new Error("Open-Meteo HTTP " + upstream.status + ": " + detail.slice(0, 180));
    }
    const data = await upstream.json();
    const current = data && data.current;
    if (!current || !Number.isFinite(Number(current.temperature_2m)) ||
        !Number.isFinite(Number(current.wind_speed_10m)) ||
        !Number.isFinite(Number(current.wind_direction_10m)) ||
        !Number.isFinite(Number(current.weather_code))) {
      throw new Error("Météo courante incomplète");
    }
    res.setHeader("Cache-Control", "s-maxage=600, stale-while-revalidate=1200");
    return res.status(200).json({
      source: "Open-Meteo · position du bateau",
      latitude: lat,
      longitude: lon,
      updatedAt: new Date().toISOString(),
      current
    });
  } catch (error) {
    return res.status(502).json({
      error: "Météo du bateau indisponible",
      detail: String(error).slice(0, 240)
    });
  }
}
