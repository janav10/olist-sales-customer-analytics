"""
Build the Olist star schema in DuckDB, run every analysis query, export the
model for Power BI and render the README charts.

    python src/run_pipeline.py

Outputs:
    data/model/*.csv          star-schema tables to load into Power BI
    outputs/<query>.csv       one file per query in sql/02_analysis_queries.sql
    docs/images/*.png         charts used in the README
"""
from __future__ import annotations

import re
from pathlib import Path

import duckdb
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import matplotlib.ticker as mtick  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SQL_DIR = ROOT / "sql"
RAW_DIR = ROOT / "data" / "raw"
MODEL_DIR = ROOT / "data" / "model"
OUT_DIR = ROOT / "outputs"
IMG_DIR = ROOT / "docs" / "images"

MODEL_TABLES = ["dim_customer", "dim_seller", "dim_product", "dim_date", "fact_orders", "fact_order_items"]
NAVY, TEAL, GREY, RED, AMBER = "#1F3A5F", "#2A9D8F", "#8D99AE", "#C8553D", "#E9C46A"


def build_model(con: duckdb.DuckDBPyConnection, raw_dir: Path = RAW_DIR) -> None:
    con.execute((SQL_DIR / "01_star_schema.sql").read_text().replace("{data_dir}", raw_dir.as_posix()))


def parse_named_queries(text: str) -> dict[str, str]:
    parts = re.split(r"^-- name:\s*(\w+)\s*$", text, flags=re.M)
    return {parts[i]: parts[i + 1].strip().rstrip(";") for i in range(1, len(parts), 2)}


def run_queries(con) -> dict:
    queries = parse_named_queries((SQL_DIR / "02_analysis_queries.sql").read_text())
    return {name: con.execute(sql).df() for name, sql in queries.items()}


def export_model(con) -> None:
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    for t in MODEL_TABLES:
        con.execute(f"COPY {t} TO '{(MODEL_DIR / f'{t}.csv').as_posix()}' (HEADER, DELIMITER ',')")


def _style(ax, title):
    ax.set_title(title, loc="left", fontsize=12, fontweight="bold", color="#222")
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)


def render_charts(r: dict) -> None:
    IMG_DIR.mkdir(parents=True, exist_ok=True)

    df = r["review_by_days_late"]
    labels = [b.split(": ")[1] for b in df.bucket]
    fig, ax = plt.subplots(figsize=(8, 4.2))
    colors = [TEAL, TEAL, AMBER, RED, RED]
    ax.bar(labels, df.avg_review_score, color=colors)
    for i, v in enumerate(df.avg_review_score):
        ax.text(i, v + 0.05, f"{v:.2f}", ha="center", fontsize=10)
    ax.set_ylim(0, 5)
    ax.set_ylabel("Average review score (1-5)")
    _style(ax, "Review score vs. delivery timing (vs. estimated date)")
    fig.tight_layout(); fig.savefig(IMG_DIR / "review_by_delivery_timing.png", dpi=150); plt.close(fig)

    df = r["late_by_customer_state"].head(10).iloc[::-1]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    ax.barh(df.state, df.late_orders, color=NAVY)
    for y, (n, rate) in enumerate(zip(df.late_orders, df.late_rate)):
        ax.text(n + 20, y, f"{int(n):,}  ({rate:.1%} late)", va="center", fontsize=9)
    ax.set_xlim(0, df.late_orders.max() * 1.35)
    ax.set_xlabel("Late orders")
    _style(ax, "Late deliveries by customer state (top 10)")
    fig.tight_layout(); fig.savefig(IMG_DIR / "late_orders_by_state.png", dpi=150); plt.close(fig)

    df = r["monthly_trend"]
    fig, ax1 = plt.subplots(figsize=(9, 4.2))
    ax1.bar(df.month, df.orders, color=GREY, label="Orders")
    ax1.set_ylabel("Delivered orders")
    ax2 = ax1.twinx()
    ax2.plot(df.month, df.late_rate, color=RED, marker="o", label="Late rate")
    ax2.yaxis.set_major_formatter(mtick.PercentFormatter(1.0))
    ax2.set_ylabel("Late rate")
    ax1.set_xticks(range(len(df)), df.month, rotation=60, fontsize=8)
    ax1.spines["top"].set_visible(False); ax2.spines["top"].set_visible(False)
    ax1.set_title("Monthly orders and late-delivery rate", loc="left", fontsize=12, fontweight="bold")
    fig.legend(loc="upper left", bbox_to_anchor=(0.08, 0.88), frameon=False)
    fig.tight_layout(); fig.savefig(IMG_DIR / "monthly_orders_late_rate.png", dpi=150); plt.close(fig)

    df = r["revenue_by_category"].head(10).iloc[::-1]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    ax.barh(df.category.str.replace("_", " "), df.revenue / 1e6, color=TEAL)
    ax.xaxis.set_major_formatter(mtick.StrMethodFormatter("R${x:,.1f}M"))
    _style(ax, "Top 10 categories by revenue")
    fig.tight_layout(); fig.savefig(IMG_DIR / "revenue_by_category.png", dpi=150); plt.close(fig)


def main() -> dict:
    OUT_DIR.mkdir(exist_ok=True)
    con = duckdb.connect()
    build_model(con)
    export_model(con)
    results = run_queries(con)
    for name, df in results.items():
        df.to_csv(OUT_DIR / f"{name}.csv", index=False)
    render_charts(results)

    k = results["kpis"].iloc[0]
    rv = results["review_by_delivery"].set_index("delivery")
    print(f"Delivered orders: {k.delivered_orders:,} | Revenue R${k.revenue:,.0f} | AOV R${k.average_order_value:.2f}")
    print(f"Late rate {k.late_rate:.1%} | Review late {rv.loc['Late', 'avg_review_score']} vs on time {rv.loc['On time', 'avg_review_score']}")
    return results


if __name__ == "__main__":
    main()
