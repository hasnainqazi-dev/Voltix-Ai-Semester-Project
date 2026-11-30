// SVG charts drawn at the container's real pixel width, so text never scales.
// Each chart has a hover readout and a table view, so no value depends on colour or hover alone.

import { useId, useLayoutEffect, useRef, useState, type MouseEvent, type ReactNode } from "react";
import type { TariffSlab } from "../api";
import {
  daysInMonth,
  formatDate,
  formatNumber,
  heatLevel,
  niceTicks,
  parseIsoDate,
  slabOf,
  type RunwayPoint,
} from "../lib";

const AXIS_WIDTH = 40;
const PAD_TOP = 20;
const PAD_BOTTOM = 26;

export function useWidth<T extends HTMLElement>() {
  const ref = useRef<T>(null);
  const [width, setWidth] = useState(0);
  useLayoutEffect(() => {
    const element = ref.current;
    if (!element) return;
    setWidth(Math.floor(element.getBoundingClientRect().width));
    const observer = new ResizeObserver(([entry]) => entry && setWidth(Math.floor(entry.contentRect.width)));
    observer.observe(element);
    return () => observer.disconnect();
  }, []);
  return [ref, width] as const;
}

const heatVar = (level: number) => `var(--heat-${level})`;

/** A column whose top corners are rounded and whose base stays square. */
function columnPath(x: number, y: number, width: number, height: number, radius = 3) {
  if (height <= 0) return "";
  const r = Math.min(radius, width / 2, height);
  return `M${x},${y + height}V${y + r}Q${x},${y} ${x + r},${y}H${x + width - r}Q${x + width},${y} ${x + width},${y + r}V${y + height}Z`;
}

function Hatch({ id, className = "hatch" }: { id: string; className?: string }) {
  return (
    <pattern id={id} patternUnits="userSpaceOnUse" width="5" height="5" patternTransform="rotate(45)">
      <rect width="5" height="5" className={`${className}-bg`} />
      <line x1="0" y1="0" x2="0" y2="5" className={`${className}-line`} />
    </pattern>
  );
}

function YAxis({ ticks, scale, left = AXIS_WIDTH, right, format }: {
  ticks: number[];
  scale: (v: number) => number;
  left?: number;
  right: number;
  format: (v: number) => string;
}) {
  return (
    <g className="axis">
      {ticks.map((tick) => (
        <g key={tick}>
          <line x1={left} x2={right} y1={scale(tick)} y2={scale(tick)} className={tick === 0 ? "baseline" : "grid"} />
          <text x={left - 8} y={scale(tick)} dy="0.32em" textAnchor="end">{format(tick)}</text>
        </g>
      ))}
    </g>
  );
}

function Tooltip({ x, y, width, children }: { x: number; y: number; width: number; children: ReactNode }) {
  const left = Math.min(Math.max(x, 80), width - 80);
  return (
    <div className="tooltip" style={{ left, top: y }} role="presentation">
      {children}
    </div>
  );
}

export function TableView({ caption, columns, rows }: { caption: string; columns: string[]; rows: ReactNode[][] }) {
  return (
    <details className="table-view">
      <summary>View as table</summary>
      <div className="table-scroll">
        <table className="data-table">
          <caption className="visually-hidden">{caption}</caption>
          <thead>
            <tr>{columns.map((column, i) => <th key={column} scope="col" className={i ? "num" : ""}>{column}</th>)}</tr>
          </thead>
          <tbody>
            {rows.map((row, i) => (
              <tr key={i}>{row.map((cell, j) => <td key={j} className={j ? "num" : ""}>{cell}</td>)}</tr>
            ))}
          </tbody>
        </table>
      </div>
    </details>
  );
}

// ---------------------------------------------------------------- column chart

export interface Column {
  key: string;
  label: string;          // axis label
  title: string;          // tooltip title
  value: number;
  detail?: string;        // second tooltip line
  /** "forecast" is hatched; "partial" is lighter; "highlight" picks one column out; a heat level colours by slab. */
  tone?: "actual" | "forecast" | "partial" | "highlight";
  heat?: number;
}

export function ColumnChart({ columns, height = 220, format, describe, labelEvery = 1, reference }: {
  columns: Column[];
  height?: number;
  format: (v: number) => string;
  describe: string;
  labelEvery?: number;
  reference?: { value: number; label: string };
}) {
  const [ref, width] = useWidth<HTMLDivElement>();
  const [hover, setHover] = useState<number | null>(null);
  const hatchId = useId().replace(/:/g, "");

  const ticks = niceTicks(Math.max(...columns.map((c) => c.value), reference?.value ?? 0, 0));
  const top = ticks[ticks.length - 1] ?? 1;
  const plotHeight = height - PAD_TOP - PAD_BOTTOM;
  const scale = (v: number) => PAD_TOP + plotHeight - (v / top) * plotHeight;
  const band = columns.length ? (width - AXIS_WIDTH) / columns.length : 0;
  const barWidth = Math.max(3, Math.min(28, band * 0.62));
  const hovered = hover === null ? undefined : columns[hover];

  return (
    <div className="chart" ref={ref}>
      {width > 0 && (
        <svg width={width} height={height} role="img" aria-label={describe} onMouseLeave={() => setHover(null)}>
          <defs><Hatch id={hatchId} /></defs>
          <YAxis ticks={ticks} scale={scale} right={width} format={format} />
          {columns.map((column, i) => {
            const x = AXIS_WIDTH + band * i + (band - barWidth) / 2;
            const y = scale(column.value);
            const fill = column.tone === "forecast" ? `url(#${hatchId})` : column.heat ? heatVar(column.heat) : undefined;
            return (
              <g key={column.key}>
                <path
                  d={columnPath(x, y, barWidth, scale(0) - y)}
                  className={`mark ${column.tone ?? "actual"}${hover !== null && hover !== i ? " dim" : ""}`}
                  style={fill ? { fill, ...(column.tone === "partial" && column.heat ? { fillOpacity: 0.42 } : {}) } : undefined}
                />
                {i % labelEvery === 0 && (
                  <text className="axis-label" x={x + barWidth / 2} y={height - 8} textAnchor="middle">{column.label}</text>
                )}
                <rect className="hit" x={AXIS_WIDTH + band * i} y={PAD_TOP} width={band} height={plotHeight}
                  onMouseEnter={() => setHover(i)} />
              </g>
            );
          })}
          {reference && (
            <g className="reference">
              <line x1={AXIS_WIDTH} x2={width} y1={scale(reference.value)} y2={scale(reference.value)} />
              <text x={width} y={scale(reference.value) - 6} textAnchor="end">{reference.label}</text>
            </g>
          )}
        </svg>
      )}
      {hovered && hover !== null && (
        <Tooltip x={AXIS_WIDTH + band * (hover + 0.5)} y={scale(hovered.value)} width={width}>
          <span className="tooltip-title">{hovered.title}</span>
          <strong>{format(hovered.value)}</strong>
          {hovered.detail && <span className="tooltip-title">{hovered.detail}</span>}
        </Tooltip>
      )}
    </div>
  );
}

// ---------------------------------------------------------------- line chart

export function LineChart({ points, height = 240, format, formatX, describe, reference }: {
  points: { x: string; y: number }[];
  height?: number;
  format: (v: number) => string;
  formatX: (x: string) => string;
  describe: string;
  reference?: { value: number; label: string };
}) {
  const [ref, width] = useWidth<HTMLDivElement>();
  const [hover, setHover] = useState<number | null>(null);
  const gradientId = useId().replace(/:/g, "");

  const ticks = niceTicks(Math.max(...points.map((p) => p.y), 0));
  const top = ticks[ticks.length - 1] ?? 1;
  const plotHeight = height - PAD_TOP - PAD_BOTTOM;
  const right = width - 12;
  const scaleY = (v: number) => PAD_TOP + plotHeight - (v / top) * plotHeight;
  const scaleX = (i: number) => AXIS_WIDTH + 8 + (points.length > 1 ? (i / (points.length - 1)) * (right - AXIS_WIDTH - 8) : 0);

  const line = points.map((p, i) => `${i ? "L" : "M"}${scaleX(i).toFixed(1)},${scaleY(p.y).toFixed(1)}`).join("");
  const area = points.length ? `${line}L${scaleX(points.length - 1)},${scaleY(0)}L${scaleX(0)},${scaleY(0)}Z` : "";
  const last = points.length - 1;
  const labelIndexes = points.length > 1 ? [0, Math.floor(last / 3), Math.floor((2 * last) / 3), last] : [0];
  const peak = points.reduce((best, p, i) => (p.y > (points[best]?.y ?? -1) ? i : best), 0);
  const hovered = hover === null ? undefined : points[hover];

  function onMove(event: MouseEvent<SVGSVGElement>) {
    const box = event.currentTarget.getBoundingClientRect();
    const fraction = (event.clientX - box.left - AXIS_WIDTH - 8) / (right - AXIS_WIDTH - 8);
    setHover(Math.min(last, Math.max(0, Math.round(fraction * last))));
  }

  return (
    <div className="chart" ref={ref}>
      {width > 0 && points.length > 0 && (
        <svg width={width} height={height} role="img" aria-label={describe} onMouseMove={onMove} onMouseLeave={() => setHover(null)}>
          <defs>
            <linearGradient id={gradientId} x1="0" x2="0" y1="0" y2="1">
              <stop offset="0" className="area-stop-top" />
              <stop offset="1" className="area-stop-bottom" />
            </linearGradient>
          </defs>
          <YAxis ticks={ticks} scale={scaleY} right={width} format={format} />
          <path d={area} style={{ fill: `url(#${gradientId})` }} />
          <path d={line} className="line" />
          {reference && (
            <g className="reference">
              <line x1={AXIS_WIDTH} x2={width} y1={scaleY(reference.value)} y2={scaleY(reference.value)} />
              <text x={AXIS_WIDTH + 12} y={scaleY(reference.value) - 6}>{reference.label}</text>
            </g>
          )}
          {labelIndexes.map((i) => (
            <text key={i} className="axis-label" x={scaleX(i)} y={height - 8}
              textAnchor={i === 0 ? "start" : i === last ? "end" : "middle"}>
              {formatX(points[i]!.x)}
            </text>
          ))}
          {hover === null && points[peak] && (
            <g className="annotation">
              <circle cx={scaleX(peak)} cy={scaleY(points[peak]!.y)} r={3.5} className="dot hollow" />
              <text x={scaleX(peak)} y={scaleY(points[peak]!.y) - 10}
                textAnchor={peak > last * 0.8 ? "end" : peak < last * 0.2 ? "start" : "middle"}>
                Peak {format(points[peak]!.y)}
              </text>
            </g>
          )}
          {hovered && hover !== null ? (
            <g>
              <line className="crosshair" x1={scaleX(hover)} x2={scaleX(hover)} y1={PAD_TOP} y2={scaleY(0)} />
              <circle className="dot" cx={scaleX(hover)} cy={scaleY(hovered.y)} r={4.5} />
            </g>
          ) : (
            <circle className="dot" cx={scaleX(last)} cy={scaleY(points[last]!.y)} r={4.5} />
          )}
        </svg>
      )}
      {hovered && hover !== null && (
        <Tooltip x={scaleX(hover)} y={scaleY(hovered.y)} width={width}>
          <span className="tooltip-title">{formatX(hovered.x)}</span>
          <strong>{format(hovered.y)}</strong>
        </Tooltip>
      )}
    </div>
  );
}

// ---------------------------------------------------------------- month runway

/**
 * The month's running total of units, recorded then forecast, against the slab limits.
 * Where the forecast crosses a limit, the day is marked: that is when the next slab's rate starts.
 */
export function RunwayChart({ month, points, slabs, height = 280 }: {
  month: string;
  points: RunwayPoint[];
  slabs: TariffSlab[];
  height?: number;
}) {
  const [ref, width] = useWidth<HTMLDivElement>();
  const [hover, setHover] = useState<number | null>(null);
  const gradientId = useId().replace(/:/g, "");

  const days = daysInMonth(month);
  const final = points[points.length - 1]?.total ?? 0;
  // Show the next slab limit only when it is near enough to matter; otherwise the line would flatten.
  const nextLimit = slabs.find((s) => s.end !== null && s.end >= final)?.end ?? final;
  const ticks = niceTicks(nextLimit <= final * 1.5 ? nextLimit * 1.04 : final * 1.12);
  const top = ticks[ticks.length - 1] ?? 1;
  const right = width - 8;
  const plotHeight = height - PAD_TOP - PAD_BOTTOM;
  const x = (day: number) => AXIS_WIDTH + 6 + (day / days) * (right - AXIS_WIDTH - 6);
  const y = (units: number) => PAD_TOP + plotHeight - (units / top) * plotHeight;
  const dayOf = (iso: string) => parseIsoDate(iso).getUTCDate();

  const actual = points.filter((p) => !p.forecast);
  const forecast = points.filter((p) => p.forecast);
  const start = points[0] ? dayOf(points[0].date) - 1 : 0;
  const lastActual = actual[actual.length - 1];

  const actualPath = actual.length
    ? `M${x(start)},${y(0)}` + actual.map((p) => `L${x(dayOf(p.date)).toFixed(1)},${y(p.total).toFixed(1)}`).join("")
    : "";
  const actualArea = actual.length ? `${actualPath}L${x(dayOf(lastActual!.date))},${y(0)}Z` : "";
  const forecastFrom = lastActual ? `M${x(dayOf(lastActual.date))},${y(lastActual.total)}` : `M${x(start)},${y(0)}`;
  const forecastPath = forecast.length
    ? forecastFrom + forecast.map((p) => `L${x(dayOf(p.date)).toFixed(1)},${y(p.total).toFixed(1)}`).join("")
    : "";

  const limits = slabs.filter((s) => s.end !== null && s.end <= top).map((s) => ({ slab: s.slab, end: s.end! }));
  const crossings = limits
    .map((limit) => ({ ...limit, point: points.find((p) => p.total > limit.end) }))
    .filter((c): c is typeof c & { point: RunwayPoint } => Boolean(c.point));

  const hovered = hover === null ? undefined : points[hover];

  function onMove(event: MouseEvent<SVGSVGElement>) {
    if (!points.length) return;
    const box = event.currentTarget.getBoundingClientRect();
    const day = ((event.clientX - box.left - AXIS_WIDTH - 6) / (right - AXIS_WIDTH - 6)) * days;
    let best = 0;
    points.forEach((p, i) => { if (Math.abs(dayOf(p.date) - day) < Math.abs(dayOf(points[best]!.date) - day)) best = i; });
    setHover(best);
  }

  const labelDays = [1, 8, 15, 22, days];

  return (
    <div className="chart runway" ref={ref}>
      {width > 0 && (
        <svg width={width} height={height} role="img" onMouseMove={onMove} onMouseLeave={() => setHover(null)}
          aria-label={`Running total of units this month: ${formatNumber(lastActual?.total ?? 0, 0)} recorded, ${formatNumber(final, 0)} expected by month end.`}>
          <defs>
            <linearGradient id={gradientId} x1="0" x2="0" y1="0" y2="1">
              <stop offset="0" className="area-stop-top" />
              <stop offset="1" className="area-stop-bottom" />
            </linearGradient>
          </defs>
          <YAxis ticks={ticks} scale={y} right={width} format={(v) => formatNumber(v, 0)} />

          {limits.map((limit) => {
            const level = heatLevel(limit.slab + 1, slabs.length);
            return (
              <g key={limit.slab} className="limit">
                <line x1={AXIS_WIDTH} x2={right} y1={y(limit.end)} y2={y(limit.end)} style={{ stroke: heatVar(level) }} />
                <rect x={AXIS_WIDTH + 6} y={y(limit.end) - 15} width={10} height={10} rx={2.5} style={{ fill: heatVar(level) }} />
                <text x={AXIS_WIDTH + 22} y={y(limit.end) - 6}>Slab {limit.slab + 1} rate above {formatNumber(limit.end, 0)} units</text>
              </g>
            );
          })}

          {lastActual && (
            <g className="today">
              <line x1={x(dayOf(lastActual.date))} x2={x(dayOf(lastActual.date))} y1={PAD_TOP - 4} y2={y(0)} />
              <text x={x(dayOf(lastActual.date)) + 6} y={y(0) - 8}>Last reading</text>
            </g>
          )}

          <path d={actualArea} style={{ fill: `url(#${gradientId})` }} />
          <path d={actualPath} className="line" />
          <path d={forecastPath} className="line forecast" />

          {crossings.map((c) => (
            <g key={c.slab} className={`crossing${c.point.forecast ? " ahead" : ""}`}>
              <circle cx={x(dayOf(c.point.date))} cy={y(c.end)} r={5} />
              <text x={x(dayOf(c.point.date))} y={y(c.end) + 20}
                textAnchor={dayOf(c.point.date) > days * 0.75 ? "end" : "middle"}>
                {c.point.forecast ? "Crosses" : "Crossed"} {formatNumber(c.end, 0)} · {formatDate(c.point.date, { year: false })}
              </text>
            </g>
          ))}

          {points.length > 0 && !hovered && (
            <g className="end-label">
              <circle cx={x(dayOf(points[points.length - 1]!.date))} cy={y(final)} r={4} className="dot forecast-dot" />
            </g>
          )}

          {labelDays.map((day) => (
            <text key={day} className="axis-label" x={x(day)} y={height - 8} textAnchor={day === days ? "end" : "middle"}>
              {day === 1 ? formatDate(`${month}-01`, { year: false }) : day}
            </text>
          ))}

          {hovered && hover !== null && (
            <g>
              <line className="crosshair" x1={x(dayOf(hovered.date))} x2={x(dayOf(hovered.date))} y1={PAD_TOP} y2={y(0)} />
              <circle className={`dot${hovered.forecast ? " forecast-dot" : ""}`} cx={x(dayOf(hovered.date))} cy={y(hovered.total)} r={4.5} />
            </g>
          )}
        </svg>
      )}
      {hovered && hover !== null && (
        <Tooltip x={x(dayOf(hovered.date))} y={y(hovered.total)} width={width}>
          <span className="tooltip-title">{formatDate(hovered.date, { weekday: true, year: false })} · {hovered.forecast ? "forecast" : "recorded"}</span>
          <strong>{formatNumber(hovered.total, 1)} units so far</strong>
          <span className="tooltip-title">{formatNumber(hovered.daily, 2)} kWh that day</span>
        </Tooltip>
      )}
    </div>
  );
}

// ---------------------------------------------------------------- slab staircase

interface Needle {
  key: string;
  value: number;
  label: string;
  kind: "used" | "projected" | "plan";
}

/**
 * The tariff as a staircase: each step is a slab, its height is the rate. Needles show where
 * the month stands now, where it is heading, and (optionally) where a plan would land.
 */
export function SlabLadder({ slabs, used, projected, plan, height = 210 }: {
  slabs: TariffSlab[];
  used: number;
  projected: number;
  plan?: number;
  height?: number;
}) {
  const [ref, width] = useWidth<HTMLDivElement>();
  const hatchId = useId().replace(/:/g, "");

  const furthest = Math.max(used, projected, plan ?? 0);
  const lastShown = Math.min(slabs.length, Math.max(3, slabOf(furthest, slabs) + 1));
  const shown = slabs.slice(0, lastShown);
  const lastSlab = shown[shown.length - 1]!;
  const domain = lastSlab.end ?? Math.max(furthest * 1.15, lastSlab.start + 100);
  const maxRate = Math.max(...shown.map((s) => s.rate));

  const labelRows = 3;
  const top = 18 + labelRows * 16;
  const bottom = height - 26;
  const left = 4;
  const right = width - 4;
  const x = (units: number) => left + (Math.min(units, domain) / domain) * (right - left);
  const stepTop = (rate: number) => bottom - (0.3 + 0.7 * (rate / maxRate)) * (bottom - top - 8);

  const needles: Needle[] = [
    { key: "used", value: used, label: `Now ${formatNumber(used, 0)}`, kind: "used" },
    { key: "projected", value: projected, label: `Month end ${formatNumber(projected, 0)}`, kind: "projected" },
  ];
  if (plan !== undefined && Math.abs(plan - projected) >= 0.5) {
    needles.push({ key: "plan", value: plan, label: `Plan ${formatNumber(plan, 0)}`, kind: "plan" });
  }
  // Put labels that would overlap on separate rows.
  const placed = [...needles].sort((a, b) => a.value - b.value).map((needle) => ({ needle, row: 0 }));
  placed.forEach((p, i) => {
    const previous = placed.slice(0, i).filter((q) => Math.abs(x(q.needle.value) - x(p.needle.value)) < 96);
    while (previous.some((q) => q.row === p.row)) p.row += 1;
  });

  return (
    <div className="chart ladder" ref={ref}>
      {width > 0 && (
        <svg width={width} height={height} role="img"
          aria-label={`Tariff slabs with the month at ${formatNumber(used, 0)} units now and ${formatNumber(projected, 0)} expected by month end.`}>
          <defs><Hatch id={hatchId} className="hatch" /></defs>

          {shown.map((slab) => {
            const from = x(slab.start - 1);
            const to = x(slab.end ?? domain);
            const level = heatLevel(slab.slab, slabs.length);
            const yTop = stepTop(slab.rate);
            const active = slabOf(projected, slabs) === slab.slab;
            return (
              <g key={slab.slab} className={`step${active ? " active" : ""}`}>
                <rect x={from + 1} y={yTop} width={Math.max(0, to - from - 2)} height={bottom - yTop}
                  className="step-fill" style={{ fill: heatVar(level) }} />
                <line x1={from + 1} x2={to - 1} y1={yTop} y2={yTop} className="step-edge" style={{ stroke: heatVar(level) }} />
                <text x={from + 8} y={yTop + 16} className="step-rate">Rs {formatNumber(slab.rate, 2)}</text>
                <text x={from + 8} y={bottom - 8} className="step-name">{slab.end === null ? `${slab.slab}+` : `S${slab.slab}`}</text>
              </g>
            );
          })}

          <rect x={x(Math.min(used, projected))} y={bottom - 6} width={Math.abs(x(projected) - x(used))} height={6}
            style={{ fill: `url(#${hatchId})` }} className="to-come" />

          <line x1={left} x2={right} y1={bottom} y2={bottom} className="ladder-base" />
          {[0, ...shown.filter((s) => s.end !== null).map((s) => s.end!)].map((tick) => (
            <text key={tick} x={x(tick)} y={height - 8} className="axis-label"
              textAnchor={tick === 0 ? "start" : x(tick) > right - 20 ? "end" : "middle"}>
              {formatNumber(tick, 0)}
            </text>
          ))}

          {placed.map(({ needle, row }) => {
            const nx = x(needle.value);
            const labelY = 14 + row * 16;
            const anchor = nx < 60 ? "start" : nx > right - 60 ? "end" : "middle";
            return (
              <g key={needle.key} className={`needle ${needle.kind}`}>
                <line x1={nx} x2={nx} y1={labelY + 4} y2={bottom} />
                <circle cx={nx} cy={bottom} r={3.5} />
                <text x={nx} y={labelY} textAnchor={anchor}>{needle.label}</text>
              </g>
            );
          })}
        </svg>
      )}
    </div>
  );
}

// ---------------------------------------------------------------- small multiples

/** Tiny bars with no axes, for previews (e.g. a 48-slot day profile). */
export function Sparkbars({ values, height = 56, label }: { values: number[]; height?: number; label: string }) {
  const max = Math.max(...values, 0) || 1;
  return (
    <svg className="sparkbars" viewBox={`0 0 ${values.length * 4} ${height}`} preserveAspectRatio="none"
      role="img" aria-label={label} height={height}>
      {values.map((v, i) => {
        const h = Math.max(1, (v / max) * (height - 2));
        return <rect key={i} x={i * 4 + 0.5} y={height - h} width={3} height={h} rx={0.8} />;
      })}
    </svg>
  );
}
