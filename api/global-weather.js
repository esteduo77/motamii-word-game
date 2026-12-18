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

  try {
    const latitude = stations.map(p => p[0]).join(",");
    const longitude = stations.map(p => p[1]).join(",");
    const params = new URLSearchParams({
      latitude,
      longitude,
      current: "temperature_2m,precipitation,weather_code,wind_speed_10m,wind_direction_10m,cloud_cover",
      wind_speed_unit: "kmh",
      timezone: "auto"
    });
    const upstream = await fetch("https://api.open-meteo.com/v1/forecast?" + params.toString(), {
      headers: { "Accept": "application/json" }
    });
    if (!upstream.ok) {
      const detail = await upstream.text();
      return res.status(502).json({ error: "Open-Meteo HTTP " + upstream.status, detail: detail.slice(0,300) });
    }
    const data = await upstream.json();
    const records = Array.isArray(data) ? data : [data];
    if (records.length !== stations.length || records.some(item => !item || !item.current)) {
      return res.status(502).json({ error: "Réponse météo incomplète", received: records.length });
    }
    res.setHeader("Cache-Control", "s-maxage=300, stale-while-revalidate=600");
    return res.status(200).json(records.map(item => ({ current: item.current })));
  } catch (error) {
    return res.status(502).json({ error: "Relais météo indisponible", detail: String(error).slice(0,300) });
  }
}
