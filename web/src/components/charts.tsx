// Small SVG charts drawn at the container's real pixel width, so text never scales.
// Each chart has a hover tooltip and a table view, so no value depends on colour or hover alone.

import { useLayoutEffect, useRef, useState, type MouseEvent, type ReactNode } from "react";
import { niceTicks } from "../lib";

const AXIS_WIDTH = 44;
const PAD_TOP = 22;
const PAD_BOTTOM = 26;

function useWidth<T extends HTMLElement>() {
  const ref = useRef<T>(null);
  const [width, setWidth] = useState(0);
  useLayoutEffect(() => {
    const element = ref.current;
    if (!element) return;
    const observer = new ResizeObserver(([entry]) => entry && setWidth(Math.floor(entry.contentRect.width)));
    observer.observe(element);
    return () => observer.disconnect();
  }, []);
  return [ref, width] as const;
}

/** A column whose top corners are rounded (4px) and whose base stays square. */
function columnPath(x: number, y: number, width: number, height: number) {
  const r = Math.min(4, width / 2, height);
  return `M${x},${y + height}V${y + r}Q${x},${y} ${x + r},${y}H${x + width - r}Q${x + width},${y} ${x + width},${y + r}V${y + height}Z`;
}

function YAxis({ ticks, scale, width, format }: {
  ticks: number[];
  scale: (v: number) => number;
  width: number;
  format: (v: number) => string;
}) {
  return (
    <g className="axis">
      {ticks.map((tick) => (
        <g key={tick}>
          <line x1={AXIS_WIDTH} x2={width} y1={scale(tick)} y2={scale(tick)} className={tick === 0 ? "baseline" : "grid"} />
          <text x={AXIS_WIDTH - 8} y={scale(tick)} dy="0.32em" textAnchor="end">{format(tick)}</text>
        </g>
      ))}
    </g>
  );
}

function Tooltip({ x, y, width, children }: { x: number; y: number; width: number; children: ReactNode }) {
  const left = Math.min(Math.max(x, 70), width - 70);
  return (
    <div className="tooltip" style={{ left, top: y }} role="presentation">
      {children}
    </div>
  );
}

export function TableView({ caption, columns, rows }: { caption: string; columns: string[]; rows: ReactNode[][] }) {
  return (
    <details className="table-view">
      <summary>Show as table</summary>
      <div className="table-scroll">
        <table>
          <caption className="visually-hidden">{caption}</caption>
          <thead>
            <tr>{columns.map((column) => <th key={column} scope="col">{column}</th>)}</tr>
          </thead>
          <tbody>
            {rows.map((row, i) => (
              <tr key={i}>{row.map((cell, j) => <td key={j}>{cell}</td>)}</tr>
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
  partial?: boolean;      // drawn lighter, for example a month that is not complete yet
}

export function ColumnChart({ columns, height = 220, format, describe, labelEvery = 1 }: {
  columns: Column[];
  height?: number;
  format: (v: number) => string;
  describe: string;
  labelEvery?: number;
}) {
  const [ref, width] = useWidth<HTMLDivElement>();
  const [hover, setHover] = useState<number | null>(null);

  const ticks = niceTicks(Math.max(...columns.map((c) => c.value), 0));
  const top = ticks[ticks.length - 1] ?? 1;
  const plotHeight = height - PAD_TOP - PAD_BOTTOM;
  const scale = (v: number) => PAD_TOP + plotHeight - (v / top) * plotHeight;
  const band = columns.length ? (width - AXIS_WIDTH) / columns.length : 0;
  const barWidth = Math.max(2, Math.min(24, band * 0.6));
  const hovered = hover === null ? undefined : columns[hover];

  return (
    <div className="chart" ref={ref}>
      {width > 0 && (
        <svg width={width} height={height} role="img" aria-label={describe} onMouseLeave={() => setHover(null)}>
          <YAxis ticks={ticks} scale={scale} width={width} format={(v) => format(v)} />
          {columns.map((column, i) => {
            const x = AXIS_WIDTH + band * i + (band - barWidth) / 2;
            const y = scale(column.value);
            return (
              <g key={column.key}>
                <path
                  d={columnPath(x, y, barWidth, scale(0) - y)}
                  className={`mark${column.partial ? " partial" : ""}${hover !== null && hover !== i ? " dim" : ""}`}
                />
                {i % labelEvery === 0 && (
                  <text className="axis-label" x={x + barWidth / 2} y={height - 8} textAnchor="middle">{column.label}</text>
                )}
                <rect
                  className="hit"
                  x={AXIS_WIDTH + band * i}
                  y={PAD_TOP}
                  width={band}
                  height={plotHeight}
                  onMouseEnter={() => setHover(i)}
                />
              </g>
            );
          })}
        </svg>
      )}
      {hovered && hover !== null && (
        <Tooltip x={AXIS_WIDTH + band * (hover + 0.5)} y={scale(hovered.value)} width={width}>
          <span className="tooltip-title">{hovered.title}</span>
          <strong>{format(hovered.value)}</strong>
        </Tooltip>
      )}
    </div>
  );
}

// ---------------------------------------------------------------- line chart

export function LineChart({ points, height = 240, format, formatX, describe }: {
  points: { x: string; y: number }[];
  height?: number;
  format: (v: number) => string;
  formatX: (x: string) => string;
  describe: string;
}) {
  const [ref, width] = useWidth<HTMLDivElement>();
  const [hover, setHover] = useState<number | null>(null);

  const ticks = niceTicks(Math.max(...points.map((p) => p.y), 0));
  const top = ticks[ticks.length - 1] ?? 1;
  const plotHeight = height - PAD_TOP - PAD_BOTTOM;
  const right = width - 12;
  const scaleY = (v: number) => PAD_TOP + plotHeight - (v / top) * plotHeight;
  const scaleX = (i: number) => AXIS_WIDTH + 8 + (points.length > 1 ? (i / (points.length - 1)) * (right - AXIS_WIDTH - 8) : 0);

  const line = points.map((p, i) => `${i ? "L" : "M"}${scaleX(i).toFixed(1)},${scaleY(p.y).toFixed(1)}`).join("");
  const area = points.length ? `${line}L${scaleX(points.length - 1)},${scaleY(0)}L${scaleX(0)},${scaleY(0)}Z` : "";
  const labelIndexes = points.length > 1 ? [0, Math.floor((points.length - 1) / 2), points.length - 1] : [0];
  const last = points.length - 1;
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
          <YAxis ticks={ticks} scale={scaleY} width={width} format={format} />
          <path d={area} className="area" />
          <path d={line} className="line" />
          {labelIndexes.map((i) => (
            <text key={i} className="axis-label" x={scaleX(i)} y={height - 8}
              textAnchor={i === 0 ? "start" : i === last ? "end" : "middle"}>
              {formatX(points[i]!.x)}
            </text>
          ))}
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
