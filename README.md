# E-Commerce Sales & Customer Experience Analytics

**SQL · DuckDB · Power BI · DAX · Python**

An end-to-end analytics project on the **[Olist Brazilian e-commerce dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)**: 99,441 real orders across 9 tables, 2016–2018. Raw tables are modeled into a SQL **star schema**, analyzed with SQL, and presented in a **Power BI dashboard** covering revenue, order value, delivery performance, customer experience and retention.

**The business question:** what's driving bad customer reviews, and what should the operations team fix first?

---

## Key findings

| Metric (delivered orders) | Value |
|---|---|
| Orders | 96,478 |
| Revenue | R$15.4M |
| Average order value | R$159.86 |
| Late deliveries | 6.8% |
| Average review score | 4.16 / 5 |
| Repeat customer rate | 3.0% |

1. **Late delivery is the biggest driver of bad reviews.** Late orders average **2.27/5**, compared with **4.29/5** for on-time orders. 62% of late orders get a 1- or 2-star review, against 9% of on-time orders.
2. **Reviews drop sharply once an order is more than a few days late.** Orders arriving 1–3 days late average 3.29; 8+ days late, 1.70.
3. **Rio de Janeiro is the biggest problem.** RJ's late rate is **12.1%**, almost 3× São Paulo's 4.5%, even though it's next door. SP and RJ together account for **51% of all late orders**.
4. **The Northeast is underserved.** Late rates run 12–21% in Alagoas (21.4%), Maranhão (17.4%), Sergipe (15.2%), Piauí, Ceará and Bahia, with average deliveries of 19–21 days.
5. **Delays are seasonal, not category-driven.** Late rates spiked to **12.4% in Nov 2017** (Black Friday) and **14–19% in Feb–Mar 2018**, with average reviews falling to about 3.8. Late rates by category stay in a narrow 5–8% band, so the problem is logistics capacity, not specific products.
6. **Retention is very low, and a late first order makes it worse.** Only 3.0% of customers order again. Customers whose first order arrived late come back at 2.5%, against 3.0% when it arrived on time, about 17% less.

### Recommendations
- **Rio de Janeiro and the Northeast:** add regional carrier capacity or fulfillment, and set more realistic delivery estimates there, since a late order is judged against its estimate.
- **Peak seasons:** plan logistics capacity ahead of Black Friday and the Feb–Mar period, when late rates tripled.
- **Recovery for late orders:** send a proactive delay notice and a voucher, because a late first order lowers the chance of a repeat purchase.
- **Weekly monitoring:** track late rate by state on the Delivery Performance page and alert when it goes above 8%.

| | |
|---|---|
| ![Review score vs delivery timing](docs/images/review_by_delivery_timing.png) | ![Late orders by state](docs/images/late_orders_by_state.png) |
| ![Monthly orders and late rate](docs/images/monthly_orders_late_rate.png) | ![Revenue by category](docs/images/revenue_by_category.png) |

## Data model (star schema)

```mermaid
erDiagram
    dim_customer ||--o{ fact_orders : customer_id
    dim_date ||--o{ fact_orders : purchase_date
    fact_orders ||--o{ fact_order_items : order_id
    dim_product ||--o{ fact_order_items : product_id
    dim_seller ||--o{ fact_order_items : seller_id
```

| Table | Grain | Rows |
|---|---|---:|
| `fact_orders` | One row per order: payment, delivery dates, late flag, review | 99,441 |
| `fact_order_items` | One row per item in an order | 112,650 |
| `dim_customer` | Customer and location (`customer_unique_id` = the real person) | 99,441 |
| `dim_product` | Product with category translated to English | 32,951 |
| `dim_seller` | Seller and location | 3,095 |
| `dim_date` | Calendar | 851 |

Modeling choices:
- Payments are summed per order (some orders are split across vouchers and cards).
- When an order has several reviews, the latest one is kept.
- An order is **late** when it's delivered after the estimated delivery date shown to the customer.
- Two categories missing from Olist's translation file are mapped by hand.

## Power BI dashboard

Four pages: **Sales Overview**, **Delivery Performance**, **Customer Experience**, **Customers & Retention**. Build steps and all DAX measures are in [`powerbi/BUILD_GUIDE.md`](powerbi/BUILD_GUIDE.md) and [`powerbi/DAX_measures.md`](powerbi/DAX_measures.md).

<!-- Add dashboard screenshots here once the .pbix is built, e.g.
![Sales Overview](docs/images/page1_sales.png)
-->

## How to run

```bash
pip install -r requirements.txt
python src/run_pipeline.py   # builds the star schema, runs all SQL, writes outputs/ and charts
pytest -q                    # data quality checks
```

## Project structure

```
├── data/raw/                     Olist source tables (gzip-compressed CSVs; DuckDB reads them directly)
├── sql/
│   ├── 01_star_schema.sql        Staging → dimensions and facts
│   └── 02_analysis_queries.sql   11 business questions
├── src/run_pipeline.py           Runs the SQL, exports the model, draws charts
├── outputs/                      Query results (CSV)
├── powerbi/                      Build guide, DAX measures, theme
├── docs/images/                  Charts
└── tests/                        Row counts, keys, late-flag logic, findings
```

## Data and license

Data: [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), licensed [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). The geolocation table isn't used and isn't included. Code is MIT licensed. Revenue figures are in Brazilian reais (R$).
