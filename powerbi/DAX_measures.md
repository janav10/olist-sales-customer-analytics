# DAX Measures

Add these to a `_Measures` table (**Home → Enter data →** name it `_Measures`). Formats are shown after each measure.

## Sales

```DAX
Orders = DISTINCTCOUNT ( fact_orders[order_id] )                              -- #,0

Revenue = SUM ( fact_orders[payment_value] )                                  -- R$#,0

Average Order Value = DIVIDE ( [Revenue], [Orders] )                          -- R$#,0.00

Product Revenue = SUM ( fact_order_items[price] )                             -- R$#,0

Freight Share % = DIVIDE ( SUM ( fact_orders[freight_value] ), SUM ( fact_orders[product_value] ) )   -- 0.0%

Revenue MoM % =
VAR prev = CALCULATE ( [Revenue], DATEADD ( dim_date[date], -1, MONTH ) )
RETURN DIVIDE ( [Revenue] - prev, prev )                                      -- 0.0%
```

## Delivery

```DAX
Late Orders =
CALCULATE ( [Orders], fact_orders[is_late] = TRUE () )                        -- #,0

Late Rate % =
DIVIDE ( [Late Orders], CALCULATE ( [Orders], NOT ISBLANK ( fact_orders[is_late] ) ) )   -- 0.0%

Avg Delivery Days = AVERAGE ( fact_orders[delivery_days] )                    -- 0.0
```

## Customer experience

```DAX
Avg Review Score = AVERAGE ( fact_orders[review_score] )                      -- 0.00

Review Score (Late) =
CALCULATE ( [Avg Review Score], fact_orders[is_late] = TRUE () )              -- 0.00

Review Score (On Time) =
CALCULATE ( [Avg Review Score], fact_orders[is_late] = FALSE () )             -- 0.00

Low Review Share % =
DIVIDE (
    CALCULATE ( [Orders], fact_orders[review_score] <= 2 ),
    CALCULATE ( [Orders], NOT ISBLANK ( fact_orders[review_score] ) )
)                                                                             -- 0.0%
```

## Customers and retention

`customer_id` is created per order, so a real person is `customer_unique_id`.

```DAX
Customers = DISTINCTCOUNT ( dim_customer[customer_unique_id] )                -- #,0

Repeat Customers =
COUNTROWS (
    FILTER (
        VALUES ( dim_customer[customer_unique_id] ),
        CALCULATE ( [Orders] ) > 1
    )
)                                                                             -- #,0

Repeat Customer Rate % = DIVIDE ( [Repeat Customers], [Customers] )           -- 0.0%

Revenue per Customer = DIVIDE ( [Revenue], [Customers] )                      -- R$#,0.00
```

## Check your numbers

With the page filter `order_status = delivered` and no other filters:

| Measure | Expected |
|---|---|
| Orders | 96,478 |
| Revenue | R$15,422,462 |
| Average Order Value | R$159.86 |
| Late Rate % | 6.8% |
| Avg Review Score | 4.16 |
| Review Score (Late) | 2.27 |
| Review Score (On Time) | 4.29 |
| Customers | 93,358 |
| Repeat Customer Rate % | 3.0% |

These match `outputs/kpis.csv`, `outputs/review_by_delivery.csv` and `outputs/customer_retention.csv`.
