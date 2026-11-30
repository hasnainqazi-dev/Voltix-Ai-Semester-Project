import { afterEach, describe, expect, it, vi } from "vitest";
import { api, ApiError } from "./api";

function mockFetch(status: number, body: unknown) {
  const fetchMock = vi.fn(async () => new Response(JSON.stringify(body), { status }));
  vi.stubGlobal("fetch", fetchMock);
  return fetchMock;
}

afterEach(() => vi.unstubAllGlobals());

describe("api client", () => {
  it("sends readings as a JSON list to the household's readings endpoint", async () => {
    const fetchMock = mockFetch(200, { saved: 2, first_date: "2024-11-01", last_date: "2024-11-02", total_readings: 2 });
    const readings = [{ date: "2024-11-01", kwh: 9.5 }, { date: "2024-11-02", kwh: 8 }];

    const result = await api.addReadings(3, readings);

    expect(result.saved).toBe(2);
    expect(fetchMock).toHaveBeenCalledWith("/api/households/3/readings", {
      method: "POST",
      body: JSON.stringify(readings),
      headers: { "Content-Type": "application/json" },
    });
  });

  it("builds query strings for month and forecast days", async () => {
    const fetchMock = mockFetch(200, {});
    await api.bill(1, "2013-11");
    await api.bill(1);
    await api.nextDays(1, 7);
    expect(fetchMock.mock.calls.map((call) => (call as unknown[])[0])).toEqual([
      "/api/households/1/bill?month=2013-11",
      "/api/households/1/bill",
      "/api/households/1/forecast/next-days?days=7",
    ]);
  });

  it("calls the tariff, estimate, reading list and delete endpoints", async () => {
    const fetchMock = mockFetch(200, { readings: [], deleted: 1 });
    await api.tariff();
    await api.estimate(212.5);
    await api.readings(2, "2013-11");
    await api.deleteReading(2, "2013-11-04");
    await api.deleteAppliance(2, 7);
    const calls = fetchMock.mock.calls.map((call) => call as unknown as [string, RequestInit | undefined]);
    expect(calls.map(([url]) => url)).toEqual([
      "/api/tariff",
      "/api/bill/estimate?units=212.5",
      "/api/households/2/readings?month=2013-11",
      "/api/households/2/readings/2013-11-04",
      "/api/households/2/appliances/7",
    ]);
    expect(calls.slice(3).map(([, init]) => init?.method)).toEqual(["DELETE", "DELETE"]);
  });

  it("unwraps list responses", async () => {
    mockFetch(200, { households: [{ id: 1, name: "Home", reading_count: 0, first_date: null, last_date: null }] });
    expect((await api.households())[0]?.name).toBe("Home");
  });

  it("turns the API's error message into an ApiError with the status", async () => {
    mockFetch(400, { error: "kWh on 2024-11-04 cannot be negative, got -3.0." });
    const error = await api.addReadings(1, [{ date: "2024-11-04", kwh: -3 }]).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ApiError);
    expect(error).toMatchObject({ status: 400, message: "kWh on 2024-11-04 cannot be negative, got -3.0." });
  });

  it("explains how to start the API when it cannot be reached", async () => {
    vi.stubGlobal("fetch", vi.fn(async () => { throw new TypeError("Failed to fetch"); }));
    await expect(api.health()).rejects.toMatchObject({ status: 0, message: expect.stringContaining("flask --app api.app run") });
  });
});
