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

  try {
    const params = new URLSearchParams({
      latitude: String(latitude),
      longitude: String(longitude),
      hourly: "temperature_2m,precipitation,weather_code,wind_speed_10m,wind_direction_10m,pressure_msl",
      forecast_days: "2",
      wind_speed_unit: "kmh",
      timezone: "auto"
    });
    const upstream = await fetch("https://api.open-meteo.com/v1/forecast?" + params.toString(), {
      headers: { Accept: "application/json" }
    });
    if (!upstream.ok) {
      const detail = await upstream.text();
      throw new Error("Open-Meteo HTTP " + upstream.status + ": " + detail.slice(0, 180));
    }
    const data = await upstream.json();
    if (!data.hourly || !Array.isArray(data.hourly.time)) {
      throw new Error("Prévision horaire indisponible");
    }
    const hours = data.hourly.time.slice(0, 24).map((time, index) => ({
      time,
      temperature: data.hourly.temperature_2m?.[index] ?? null,
      precipitation: data.hourly.precipitation?.[index] ?? null,
      weatherCode: data.hourly.weather_code?.[index] ?? null,
      windSpeed: data.hourly.wind_speed_10m?.[index] ?? null,
      windDirection: data.hourly.wind_direction_10m?.[index] ?? null,
      pressure: data.hourly.pressure_msl?.[index] ?? null
    }));
    res.setHeader("Cache-Control", "s-maxage=900, stale-while-revalidate=1800");
    return res.status(200).json({
      source: "Open-Meteo · prévision horaire",
      latitude,
      longitude,
      timezone: data.timezone || "auto",
      updatedAt: new Date().toISOString(),
      hours
    });
  } catch (error) {
    return res.status(502).json({
      error: "Prévision horaire indisponible",
      detail: String(error).slice(0, 240)
    });
  }
}