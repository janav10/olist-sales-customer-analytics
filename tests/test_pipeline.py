"""Data quality and result checks on the real Olist data. Run with: pytest -q"""
import sys
from pathlib import Path

import duckdb
import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

import run_pipeline  # noqa: E402


@pytest.fixture(scope="module")
def con():
    c = duckdb.connect()
    run_pipeline.build_model(c)
    return c


@pytest.fixture(scope="module")
def results(con):
    return run_pipeline.run_queries(con)


def one(con, sql):
    return con.execute(sql).fetchone()[0]


def test_row_counts_match_source(con):
    assert one(con, "SELECT COUNT(*) FROM fact_orders") == 99_441
    assert one(con, "SELECT COUNT(*) FROM fact_order_items") == 112_650
    assert one(con, "SELECT COUNT(*) FROM dim_product") == 32_951


def test_primary_keys_unique(con):
    assert one(con, "SELECT COUNT(*) - COUNT(DISTINCT order_id) FROM fact_orders") == 0
    assert one(con, "SELECT COUNT(*) - COUNT(DISTINCT customer_id) FROM dim_customer") == 0
    assert one(con, "SELECT COUNT(*) - COUNT(DISTINCT product_id) FROM dim_product") == 0
    assert one(con, "SELECT COUNT(*) FROM (SELECT order_id, order_item_id FROM fact_order_items "
                    "GROUP BY 1, 2 HAVING COUNT(*) > 1)") == 0


def test_foreign_keys_resolve(con):
    assert one(con, "SELECT COUNT(*) FROM fact_orders o LEFT JOIN dim_customer c USING (customer_id) "
                    "WHERE c.customer_id IS NULL") == 0
    assert one(con, "SELECT COUNT(*) FROM fact_order_items f LEFT JOIN dim_product p USING (product_id) "
                    "WHERE p.product_id IS NULL") == 0
    assert one(con, "SELECT COUNT(*) FROM fact_order_items f LEFT JOIN dim_seller s USING (seller_id) "
                    "WHERE s.seller_id IS NULL") == 0


def test_every_category_translated(con):
    assert one(con, "SELECT COUNT(*) FROM dim_product WHERE category NOT IN "
                    "(SELECT product_category_name_english FROM stg_categories) "
                    "AND category NOT IN ('unknown', 'pc_gamer', 'kitchen_portables_food_prep')") == 0


def test_late_flag_consistent(con):
    assert one(con, "SELECT COUNT(*) FROM fact_orders WHERE is_late AND days_vs_estimate <= 0") == 0
    assert one(con, "SELECT COUNT(*) FROM fact_orders WHERE NOT is_late AND days_vs_estimate > 0") == 0


def test_headline_findings(results):
    rv = results["review_by_delivery"].set_index("delivery")
    assert rv.loc["Late", "avg_review_score"] < 2.5 < 4.0 < rv.loc["On time", "avg_review_score"]
    k = results["kpis"].iloc[0]
    assert k.delivered_orders == 96_478
    assert 0.05 < k.late_rate < 0.09
    assert 0.02 < results["customer_retention"].iloc[0].repeat_rate < 0.04


def test_every_query_returns_rows(results):
    for name, df in results.items():
        assert len(df) > 0, name
