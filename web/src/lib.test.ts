import { describe, expect, it } from "vitest";
import type { TariffSlab } from "./api";
import {
  addDays,
  addMonths,
  applianceUnits,
  calendarWeeks,
  daysInMonth,
  firstCrossing,
  formatMonthLong,
  formatRupeeChange,
  heatLevel,
  missingDays,
  monthRange,
  runway,
  slabOf,
  weekdayAverages,
  formatDate,
  formatMonth,
  formatRupees,
  isValidIsoDate,
  nextReadingDate,
  niceTicks,
  parseReadings,
} from "./lib";

describe("formatting", () => {
  it("formats months, dates and rupees", () => {
    expect(formatMonth("2013-11")).toBe("Nov 2013");
    expect(formatDate("2013-11-05")).toBe("5 Nov 2013");
    expect(formatDate("2013-11-05", { weekday: true, year: false })).toBe("Tue 5 Nov");
    expect(formatRupees(1157.36)).toBe("Rs 1,157");
  });
});

describe("dates", () => {
  it("validates real calendar dates only", () => {
    expect(isValidIsoDate("2024-02-29")).toBe(true);
    expect(isValidIsoDate("2023-02-29")).toBe(false);
    expect(isValidIsoDate("2024-13-01")).toBe(false);
    expect(isValidIsoDate("1/11/2024")).toBe(false);
  });

  it("adds days across month and year ends", () => {
    expect(addDays("2013-12-31", 1)).toBe("2014-01-01");
    expect(addDays("2024-03-01", -1)).toBe("2024-02-29");
  });

  it("suggests the day after the last reading, never a future day", () => {
    expect(nextReadingDate("2013-11-15", "2026-11-29")).toBe("2013-11-16");
    expect(nextReadingDate("2026-11-29", "2026-11-29")).toBe("2026-11-29");
    expect(nextReadingDate(null, "2026-11-29")).toBe("2026-11-29");
  });
});

describe("parseReadings", () => {
  it("reads several separators and skips a header and blank lines", () => {
    const { readings, errors } = parseReadings("date,kwh\n2024-11-01, 9.5\n\n2024-11-02\t8\n2024-11-03; 0");
    expect(errors).toEqual([]);
    expect(readings).toEqual([
      { date: "2024-11-01", kwh: 9.5 },
      { date: "2024-11-02", kwh: 8 },
      { date: "2024-11-03", kwh: 0 },
    ]);
  });

  it("reports each bad line with its line number", () => {
    const { readings, errors } = parseReadings("2024-11-01, -2\n2024-11-31, 4\n2024-11-02, abc\n2024-11-03\n2024-11-04, 1\n2024-11-04, 2");
    expect(readings).toEqual([{ date: "2024-11-04", kwh: 1 }]);
    expect(errors).toEqual([
      "Line 1: kWh cannot be negative.",
      'Line 2: "2024-11-31" is not a date like 2024-11-01.',
      'Line 3: "abc" is not a number.',
      'Line 4: "" is not a number.',
      "Line 6: 2024-11-04 appears twice.",
    ]);
  });
});

describe("niceTicks", () => {
  it("returns round ticks that cover the maximum", () => {
    expect(niceTicks(106.5)).toEqual([0, 50, 100, 150]);
    expect(niceTicks(9)).toEqual([0, 2.5, 5, 7.5, 10]);
    expect(niceTicks(0)).toEqual([0, 1]);
  });
});

describe("months and calendars", () => {
  it("counts days, steps months and lists a range", () => {
    expect(daysInMonth("2024-02")).toBe(29);
    expect(daysInMonth("2013-11")).toBe(30);
    expect(addMonths("2013-11", 2)).toBe("2014-01");
    expect(addMonths("2014-01", -1)).toBe("2013-12");
    expect(monthRange("2013-11", "2014-02")).toEqual(["2013-11", "2013-12", "2014-01", "2014-02"]);
    expect(formatMonthLong("2013-11")).toBe("November 2013");
  });

  it("lays a month out in Monday-first weeks", () => {
    const weeks = calendarWeeks("2013-11"); // 1 Nov 2013 was a Friday
    expect(weeks[0]).toEqual([null, null, null, null, "2013-11-01", "2013-11-02", "2013-11-03"]);
    expect(weeks.every((week) => week.length === 7)).toBe(true);
    expect(weeks.flat().filter(Boolean)).toHaveLength(30);
  });

  it("finds days without a reading between the first and last reading only", () => {
    const readings = [{ date: "2013-11-01", kwh: 1 }, { date: "2013-11-04", kwh: 1 }];
    expect(missingDays("2013-11", readings, "2013-10-20", "2013-11-04")).toEqual(["2013-11-02", "2013-11-03"]);
    expect(missingDays("2013-11", readings, "2013-11-03", "2013-11-04")).toEqual(["2013-11-03"]);
    expect(missingDays("2013-11", [], null, null)).toEqual([]);
  });
});

const SLABS: TariffSlab[] = [
  { slab: 1, start: 1, end: 100, rate: 7.74 },
  { slab: 2, start: 101, end: 200, rate: 10.06 },
  { slab: 3, start: 201, end: null, rate: 12.15 },
];

describe("slabs", () => {
  it("puts a slab's own limit in that slab, like core", () => {
    expect(slabOf(0, SLABS)).toBe(1);
    expect(slabOf(100, SLABS)).toBe(1);
    expect(slabOf(100.5, SLABS)).toBe(2);
    expect(slabOf(5000, SLABS)).toBe(3);
  });

  it("spreads any number of slabs over the 8-step heat scale", () => {
    expect([1, 2, 3].map((s) => heatLevel(s, 3))).toEqual([1, 5, 8]);
    expect(heatLevel(8, 8)).toBe(8);
    expect(heatLevel(1, 1)).toBe(1);
  });
});

describe("runway", () => {
  it("adds forecast days after the recorded ones and finds the crossing day", () => {
    const points = runway(
      [{ date: "2013-11-02", kwh: 40 }, { date: "2013-11-01", kwh: 50 }],
      [{ date: "2013-11-02", kwh: 99 }, { date: "2013-11-03", kwh: 20 }],
    );
    expect(points.map((p) => [p.date, p.total, p.forecast])).toEqual([
      ["2013-11-01", 50, false],
      ["2013-11-02", 90, false],
      ["2013-11-03", 110, true],
    ]);
    expect(firstCrossing(points, 100)?.date).toBe("2013-11-03");
    expect(firstCrossing(points, 200)).toBeUndefined();
  });
});

describe("patterns and previews", () => {
  it("averages each weekday, Monday first", () => {
    const result = weekdayAverages([
      { date: "2013-11-04", kwh: 2 }, // Monday
      { date: "2013-11-11", kwh: 4 }, // Monday
      { date: "2013-11-10", kwh: 9 }, // Sunday
    ]);
    expect(result[0]).toEqual({ weekday: "Mon", average: 3, days: 2 });
    expect(result[6]).toEqual({ weekday: "Sun", average: 9, days: 1 });
    expect(result[2]!.days).toBe(0);
  });

  it("previews appliance units and signs rupee changes", () => {
    expect(applianceUnits(1500, 2)).toBe(90);
    expect(formatRupeeChange(-76.4)).toBe("−Rs 76");
    expect(formatRupeeChange(120)).toBe("+Rs 120");
  });
});
