# Power BI Build Guide

Builds the 4-page **E-Commerce Sales & Customer Experience** dashboard in Power BI Desktop (free, Windows). Plan on about an hour.

## 0. Create the model files

Run the pipeline once. It builds the star schema and writes it to `data/model/`:

```bash
pip install -r requirements.txt
python src/run_pipeline.py
```

## 1. Load the data

**Get data → Text/CSV** and load these six files from `data/model/`:

`fact_orders.csv`, `fact_order_items.csv`, `dim_customer.csv`, `dim_seller.csv`, `dim_product.csv`, `dim_date.csv`

In **Transform data**, check the types:
- `purchase_date`, `date` → **Date**
- `order_purchase_timestamp`, `order_delivered_customer_date`, `order_estimated_delivery_date` → **Date/Time**
- `payment_value`, `product_value`, `freight_value`, `price` → **Decimal number**; `review_score`, `delivery_days`, `days_vs_estimate` → **Whole number**
- `is_late` → **True/False**

Mark `dim_date` as the date table (**Table tools → Mark as date table → `date`**) and sort `year_month` by `date`.

## 2. Relationships (Model view)

All **many-to-one, single direction**:

| From (many) | To (one) |
|---|---|
| `fact_orders[customer_id]` | `dim_customer[customer_id]` |
| `fact_orders[purchase_date]` | `dim_date[date]` |
| `fact_order_items[order_id]` | `fact_orders[order_id]` |
| `fact_order_items[product_id]` | `dim_product[product_id]` |
| `fact_order_items[seller_id]` | `dim_seller[seller_id]` |

Leave `fact_order_items[customer_id]` and `fact_order_items[purchase_date]` unrelated (they'd create ambiguous paths). Item-level visuals filter through `fact_orders`.

## 3. Measures

Create a `_Measures` table and add everything in [`DAX_measures.md`](DAX_measures.md).

Add a **page-level filter** `fact_orders[order_status] = delivered` on every page, so all numbers describe delivered orders.

## 4. Report pages

Apply the theme first: **View → Themes → Browse for themes →** `powerbi/theme.json`.

### Page 1: Sales Overview
- **Cards:** Revenue, Orders, Average Order Value, Avg Review Score
- **Line + column chart:** `dim_date[year_month]` on the axis, Orders as columns, Revenue as the line
- **Bar chart:** Revenue by `dim_product[category]` (Top 10 visual filter)
- **Map / filled map:** Revenue by `dim_customer[customer_state]`
- **Slicers:** Year, Customer State

### Page 2: Delivery Performance
- **Cards:** Late Rate %, Avg Delivery Days, Late Orders
- **Line + column chart:** Orders (columns) and Late Rate % (line) by `year_month`. Feb–Mar 2018 should stand out.
- **Bar chart:** Late Orders by `customer_state`, with Late Rate % in the tooltip
- **Table:** seller_state | Orders | Late Rate %, with conditional formatting

### Page 3: Customer Experience
- **Clustered column:** Avg Review Score by Delivery Timing. Add this column to `fact_orders` first:

```DAX
Delivery Timing =
SWITCH (
    TRUE (),
    ISBLANK ( fact_orders[days_vs_estimate] ), "Not delivered",
    fact_orders[days_vs_estimate] <= -7, "1. 7+ days early",
    fact_orders[days_vs_estimate] <= 0, "2. 0-6 days early",
    fact_orders[days_vs_estimate] <= 3, "3. 1-3 days late",
    fact_orders[days_vs_estimate] <= 7, "4. 4-7 days late",
    "5. 8+ days late"
)
```

- **Cards:** Review Score (Late) and Review Score (On Time) side by side
- **100% stacked bar:** share of each `review_score` (1-5) for late vs. on-time orders

### Page 4: Customers & Retention
- **Cards:** Customers, Repeat Customer Rate %
- **Donut:** Revenue by `main_payment_type`
- **Column chart:** Average Order Value by `main_payment_type`
- **Table:** top 15 categories with Revenue, Orders, Avg Review Score

## 5. Finish

1. Check your totals against the table at the end of `DAX_measures.md`.
2. Save as `powerbi/Olist_Sales_Customer_Analytics.pbix`.
3. Screenshot each page to `docs/images/` as `page1_sales.png`, `page2_delivery.png`, `page3_experience.png`, `page4_customers.png`.
4. Upload them to GitHub and add the screenshots to the README.
