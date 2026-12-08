/*
===============================================================================
ZEPTO DATA ANALYTICS PROJECT | MYSQL 8.0+
===============================================================================
Source workbook: Zepto_Dataset.xlsx
Sheets/tables: Customers, Products, Orders, Transactions, Ratings, Delivery

Dataset profile (verified from the supplied workbook):
- Customers: 15,000 rows
- Products: 15,000 rows
- Orders: 15,000 rows
- Transactions: 15,000 rows
- Ratings: 15,000 rows
- Delivery: 15,000 rows
- Order dates: 2024-03-06 through 2025-03-06
- Ratings contain NULL values and repeated RT_ID values. Therefore RT_ID is
  intentionally NOT declared as a primary key.
- Delivery contains unused/empty spreadsheet columns; they are omitted here.
- Orders.C_ID, Orders.P_ID and Orders.DP_ID match the corresponding dimension
  tables in the supplied workbook.
- Transactions and Ratings can contain multiple rows for an order. Aggregate
  them before joining to Orders to avoid multiplying order-level metrics.

IMPORTANT IMPORT NOTE:
Export each Excel sheet as a CSV with the table name shown above, then import
the CSVs into the matching MySQL tables. Create the database and tables first.
This script creates the schema and provides analysis queries; it does not
automatically import the XLSX workbook.

BUSINESS METRIC ASSUMPTION:
Estimated order value = (Products.Price * Orders.Qty) - Orders.Coupon_Discount.
Coupon_Discount is treated as a flat order-level amount because the workbook
stores it as an integer but does not document whether it is a percentage.
Review this assumption before publishing business conclusions.

Run on MySQL 8.0+ (CTEs and window functions are used).
===============================================================================
*/

CREATE DATABASE IF NOT EXISTS zepto_analysis;
USE zepto_analysis;

-- ---------------------------------------------------------------------------
-- 0. TABLE SCHEMA
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS Customers (
    C_ID        VARCHAR(20) PRIMARY KEY,
    CName       VARCHAR(100),
    email       VARCHAR(150),
    gender      VARCHAR(20),
    Age         INT,
    City        VARCHAR(100),
    State       VARCHAR(100),
    Address     VARCHAR(255),
    created_date DATE
);

CREATE TABLE IF NOT EXISTS Products (
    P_ID       VARCHAR(20) PRIMARY KEY,
    PName      VARCHAR(150),
    Category   VARCHAR(100),
    Brand      VARCHAR(100),
    Price      DECIMAL(12,2)
);

CREATE TABLE IF NOT EXISTS Delivery (
    DP_ID              VARCHAR(20) PRIMARY KEY,
    DP_name            VARCHAR(100),
    `Delivery Partner` VARCHAR(100)
);

CREATE TABLE IF NOT EXISTS Orders (
    Or_ID           VARCHAR(20) PRIMARY KEY,
    C_ID            VARCHAR(20),
    P_ID            VARCHAR(20),
    Order_Date      DATE,
    Order_Time      TIME,
    Qty             INT,
    Coupon          VARCHAR(50),
    Coupon_Discount DECIMAL(12,2),
    DP_ID           VARCHAR(20),
    CONSTRAINT fk_orders_customer FOREIGN KEY (C_ID) REFERENCES Customers(C_ID),
    CONSTRAINT fk_orders_product FOREIGN KEY (P_ID) REFERENCES Products(P_ID),
    CONSTRAINT fk_orders_delivery FOREIGN KEY (DP_ID) REFERENCES Delivery(DP_ID),
    INDEX idx_orders_date (Order_Date),
    INDEX idx_orders_customer (C_ID),
    INDEX idx_orders_product (P_ID)
);

CREATE TABLE IF NOT EXISTS Transactions (
    Tr_ID              VARCHAR(20) PRIMARY KEY,
    Or_ID              VARCHAR(20),
    Transaction_Mode   VARCHAR(50),
    Transaction_Status VARCHAR(30),
    INDEX idx_transactions_order (Or_ID),
    CONSTRAINT fk_transactions_order FOREIGN KEY (Or_ID) REFERENCES Orders(Or_ID)
);

CREATE TABLE IF NOT EXISTS Ratings (
    RT_ID                    VARCHAR(20),
    Or_ID                    VARCHAR(20),
    Prod_Rating              DECIMAL(3,1),
    `Delivery/Service_Rating` DECIMAL(3,1),
    INDEX idx_ratings_order (Or_ID),
    CONSTRAINT fk_ratings_order FOREIGN KEY (Or_ID) REFERENCES Orders(Or_ID)
);

-- ---------------------------------------------------------------------------
-- 1. BASIC DATASET EXPLORATION
-- Q1. How many records are present in each table?
-- ---------------------------------------------------------------------------
SELECT 'Customers' AS table_name, COUNT(*) AS total_rows FROM Customers
UNION ALL
SELECT 'Products', COUNT(*) FROM Products
UNION ALL
SELECT 'Orders', COUNT(*) FROM Orders
UNION ALL
SELECT 'Transactions', COUNT(*) FROM Transactions
UNION ALL
SELECT 'Ratings', COUNT(*) FROM Ratings
UNION ALL
SELECT 'Delivery', COUNT(*) FROM Delivery;

-- ---------------------------------------------------------------------------
-- Q2. What are the minimum and maximum order dates, and how many order days
-- are represented in the dataset?
-- ---------------------------------------------------------------------------
SELECT
    MIN(Order_Date) AS first_order_date,
    MAX(Order_Date) AS last_order_date,
    COUNT(DISTINCT Order_Date) AS active_order_days
FROM Orders;

-- ---------------------------------------------------------------------------
-- Q3. Which product categories and brands are present, and how many products
-- does each category contain?
-- ---------------------------------------------------------------------------
SELECT
    Category,
    COUNT(*) AS product_count,
    COUNT(DISTINCT Brand) AS brand_count
FROM Products
GROUP BY Category
ORDER BY product_count DESC;

-- ---------------------------------------------------------------------------
-- 2. SALES AND PRODUCT ANALYSIS
-- Q4. What is the daily order volume?
-- ---------------------------------------------------------------------------
SELECT
    Order_Date,
    COUNT(*) AS total_orders,
    SUM(Qty) AS units_sold
FROM Orders
GROUP BY Order_Date
ORDER BY Order_Date;

-- ---------------------------------------------------------------------------
-- Q5. What are the monthly estimated sales and order volumes?
-- Assumption: discount is a flat amount per order (see note above).
-- ---------------------------------------------------------------------------
SELECT
    DATE_FORMAT(o.Order_Date, '%Y-%m') AS order_month,
    COUNT(*) AS total_orders,
    SUM(o.Qty) AS units_sold,
    ROUND(SUM(p.Price * o.Qty), 2) AS gross_sales,
    ROUND(SUM(o.Coupon_Discount), 2) AS total_discount,
    ROUND(SUM((p.Price * o.Qty) - o.Coupon_Discount), 2) AS estimated_net_sales
FROM Orders o
JOIN Products p ON o.P_ID = p.P_ID
GROUP BY DATE_FORMAT(o.Order_Date, '%Y-%m')
ORDER BY order_month;

-- ---------------------------------------------------------------------------
-- Q6. Which are the top 10 products by units sold and estimated net sales?
-- ---------------------------------------------------------------------------
SELECT
    p.P_ID,
    p.PName,
    p.Category,
    p.Brand,
    SUM(o.Qty) AS units_sold,
    ROUND(SUM((p.Price * o.Qty) - o.Coupon_Discount), 2) AS estimated_net_sales
FROM Orders o
JOIN Products p ON o.P_ID = p.P_ID
GROUP BY p.P_ID, p.PName, p.Category, p.Brand
ORDER BY units_sold DESC, estimated_net_sales DESC
LIMIT 10;

-- ---------------------------------------------------------------------------
-- Q7. Which product categories generate the highest estimated net sales?
-- ---------------------------------------------------------------------------
SELECT
    p.Category,
    COUNT(DISTINCT o.Or_ID) AS order_count,
    SUM(o.Qty) AS units_sold,
    ROUND(SUM((p.Price * o.Qty) - o.Coupon_Discount), 2) AS estimated_net_sales
FROM Orders o
JOIN Products p ON o.P_ID = p.P_ID
GROUP BY p.Category
ORDER BY estimated_net_sales DESC;

-- ---------------------------------------------------------------------------
-- Q8. Which brands have the highest sales contribution?
-- ---------------------------------------------------------------------------
SELECT
    p.Brand,
    COUNT(DISTINCT o.Or_ID) AS order_count,
    SUM(o.Qty) AS units_sold,
    ROUND(SUM((p.Price * o.Qty) - o.Coupon_Discount), 2) AS estimated_net_sales
FROM Orders o
JOIN Products p ON o.P_ID = p.P_ID
GROUP BY p.Brand
ORDER BY estimated_net_sales DESC;

-- ---------------------------------------------------------------------------
-- 3. CUSTOMER ANALYSIS
-- Q9. Who are the top 10 customers by estimated lifetime spend?
-- ---------------------------------------------------------------------------
SELECT
    c.C_ID,
    c.CName,
    c.City,
    c.State,
    COUNT(o.Or_ID) AS total_orders,
    SUM(o.Qty) AS total_units,
    ROUND(SUM((p.Price * o.Qty) - o.Coupon_Discount), 2) AS estimated_lifetime_spend
FROM Customers c
JOIN Orders o ON c.C_ID = o.C_ID
JOIN Products p ON o.P_ID = p.P_ID
GROUP BY c.C_ID, c.CName, c.City, c.State
ORDER BY estimated_lifetime_spend DESC
LIMIT 10;

-- ---------------------------------------------------------------------------
-- Q10. Which customers have placed more than one order (repeat customers)?
-- ---------------------------------------------------------------------------
SELECT
    c.C_ID,
    c.CName,
    c.City,
    COUNT(o.Or_ID) AS total_orders
FROM Customers c
JOIN Orders o ON c.C_ID = o.C_ID
GROUP BY c.C_ID, c.CName, c.City
HAVING COUNT(o.Or_ID) > 1
ORDER BY total_orders DESC;

-- ---------------------------------------------------------------------------
-- Q11. What percentage of registered customers have placed at least one order?
-- ---------------------------------------------------------------------------
SELECT
    COUNT(DISTINCT o.C_ID) AS customers_with_orders,
    (SELECT COUNT(*) FROM Customers) AS total_registered_customers,
    ROUND(
        100.0 * COUNT(DISTINCT o.C_ID) /
        NULLIF((SELECT COUNT(*) FROM Customers), 0), 2
    ) AS customer_conversion_pct
FROM Orders o;

-- ---------------------------------------------------------------------------
-- Q12. Which cities contribute the most orders and estimated net sales?
-- ---------------------------------------------------------------------------
SELECT
    c.City,
    c.State,
    COUNT(o.Or_ID) AS total_orders,
    COUNT(DISTINCT c.C_ID) AS ordering_customers,
    ROUND(SUM((p.Price * o.Qty) - o.Coupon_Discount), 2) AS estimated_net_sales
FROM Orders o
JOIN Customers c ON o.C_ID = c.C_ID
JOIN Products p ON o.P_ID = p.P_ID
GROUP BY c.City, c.State
ORDER BY estimated_net_sales DESC
LIMIT 15;

-- ---------------------------------------------------------------------------
-- Q13. How does customer age group relate to order volume?
-- ---------------------------------------------------------------------------
SELECT
    CASE
        WHEN c.Age < 20 THEN 'Under 20'
        WHEN c.Age BETWEEN 20 AND 29 THEN '20-29'
        WHEN c.Age BETWEEN 30 AND 39 THEN '30-39'
        WHEN c.Age BETWEEN 40 AND 49 THEN '40-49'
        WHEN c.Age BETWEEN 50 AND 59 THEN '50-59'
        ELSE '60+'
    END AS age_group,
    COUNT(o.Or_ID) AS total_orders,
    COUNT(DISTINCT c.C_ID) AS ordering_customers,
    ROUND(SUM((p.Price * o.Qty) - o.Coupon_Discount), 2) AS estimated_net_sales
FROM Customers c
JOIN Orders o ON c.C_ID = o.C_ID
JOIN Products p ON o.P_ID = p.P_ID
GROUP BY age_group
ORDER BY total_orders DESC;

-- ---------------------------------------------------------------------------
-- 4. COUPON AND PAYMENT ANALYSIS
-- Q14. Which coupons are used most often, and how much discount is recorded?
-- ---------------------------------------------------------------------------
SELECT
    Coupon,
    COUNT(*) AS orders_using_coupon,
    SUM(Qty) AS units_sold,
    ROUND(SUM(Coupon_Discount), 2) AS total_recorded_discount,
    ROUND(AVG(Coupon_Discount), 2) AS avg_discount_per_order
FROM Orders
GROUP BY Coupon
ORDER BY orders_using_coupon DESC;

-- ---------------------------------------------------------------------------
-- Q15. What is the success rate of each transaction mode?
-- This is transaction-row level, not distinct-order level.
-- ---------------------------------------------------------------------------
SELECT
    Transaction_Mode,
    COUNT(*) AS total_transactions,
    SUM(CASE WHEN Transaction_Status = 'Success' THEN 1 ELSE 0 END) AS successful_transactions,
    SUM(CASE WHEN Transaction_Status = 'Failed' THEN 1 ELSE 0 END) AS failed_transactions,
    ROUND(
        100.0 * SUM(CASE WHEN Transaction_Status = 'Success' THEN 1 ELSE 0 END) /
        NULLIF(COUNT(*), 0), 2
    ) AS success_rate_pct
FROM Transactions
GROUP BY Transaction_Mode
ORDER BY success_rate_pct DESC;

-- ---------------------------------------------------------------------------
-- Q16. Which transaction modes have the highest number of failed transactions?
-- ---------------------------------------------------------------------------
SELECT
    Transaction_Mode,
    COUNT(*) AS failed_transaction_count
FROM Transactions
WHERE Transaction_Status = 'Failed'
GROUP BY Transaction_Mode
ORDER BY failed_transaction_count DESC;

-- ---------------------------------------------------------------------------
-- Q17. How many orders have at least one successful transaction?
-- Multiple transaction attempts are collapsed to one row per order.
-- ---------------------------------------------------------------------------
WITH order_payment AS (
    SELECT
        Or_ID,
        MAX(CASE WHEN Transaction_Status = 'Success' THEN 1 ELSE 0 END) AS has_success
    FROM Transactions
    GROUP BY Or_ID
)
SELECT
    COUNT(*) AS orders_with_transaction_records,
    SUM(has_success) AS orders_with_successful_payment,
    SUM(CASE WHEN has_success = 0 THEN 1 ELSE 0 END) AS orders_without_successful_payment,
    ROUND(100.0 * SUM(has_success) / NULLIF(COUNT(*), 0), 2) AS successful_order_payment_pct
FROM order_payment;

-- ---------------------------------------------------------------------------
-- 5. DELIVERY AND CUSTOMER EXPERIENCE
-- Q18. Which delivery partners handle the most orders?
-- ---------------------------------------------------------------------------
SELECT
    d.`Delivery Partner` AS delivery_company,
    COUNT(o.Or_ID) AS total_orders,
    COUNT(DISTINCT d.DP_ID) AS delivery_partner_ids
FROM Orders o
JOIN Delivery d ON o.DP_ID = d.DP_ID
GROUP BY d.`Delivery Partner`
ORDER BY total_orders DESC;

-- ---------------------------------------------------------------------------
-- Q19. What are the average product and delivery ratings by delivery company?
-- Ratings are first aggregated per order to prevent join fan-out.
-- ---------------------------------------------------------------------------
WITH rating_per_order AS (
    SELECT
        Or_ID,
        AVG(Prod_Rating) AS avg_product_rating,
        AVG(`Delivery/Service_Rating`) AS avg_delivery_rating
    FROM Ratings
    GROUP BY Or_ID
)
SELECT
    d.`Delivery Partner` AS delivery_company,
    COUNT(DISTINCT o.Or_ID) AS orders_handled,
    ROUND(AVG(r.avg_product_rating), 2) AS avg_product_rating,
    ROUND(AVG(r.avg_delivery_rating), 2) AS avg_delivery_rating
FROM Orders o
JOIN Delivery d ON o.DP_ID = d.DP_ID
LEFT JOIN rating_per_order r ON o.Or_ID = r.Or_ID
GROUP BY d.`Delivery Partner`
ORDER BY avg_delivery_rating DESC;

-- ---------------------------------------------------------------------------
-- Q20. Which products have the lowest average product ratings?
-- NULL ratings are excluded automatically by AVG().
-- ---------------------------------------------------------------------------
SELECT
    p.P_ID,
    p.PName,
    p.Category,
    COUNT(r.Prod_Rating) AS rating_count,
    ROUND(AVG(r.Prod_Rating), 2) AS avg_product_rating
FROM Products p
JOIN Orders o ON p.P_ID = o.P_ID
JOIN Ratings r ON o.Or_ID = r.Or_ID
GROUP BY p.P_ID, p.PName, p.Category
HAVING COUNT(r.Prod_Rating) >= 5
ORDER BY avg_product_rating ASC
LIMIT 20;

-- ---------------------------------------------------------------------------
-- Q21. What is the distribution of product ratings?
-- ---------------------------------------------------------------------------
SELECT
    Prod_Rating,
    COUNT(*) AS number_of_ratings,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM Ratings WHERE Prod_Rating IS NOT NULL), 2)
        AS rating_share_pct
FROM Ratings
WHERE Prod_Rating IS NOT NULL
GROUP BY Prod_Rating
ORDER BY Prod_Rating;

-- ---------------------------------------------------------------------------
-- 6. TIME-BASED AND ADVANCED ANALYSIS
-- Q22. During which hours are the most orders placed?
-- ---------------------------------------------------------------------------
SELECT
    HOUR(Order_Time) AS order_hour,
    COUNT(*) AS total_orders,
    SUM(Qty) AS units_sold
FROM Orders
GROUP BY HOUR(Order_Time)
ORDER BY total_orders DESC;

-- ---------------------------------------------------------------------------
-- Q23. Rank products by estimated net sales within each category.
-- Uses the MySQL 8.0 RANK() window function.
-- ---------------------------------------------------------------------------
WITH product_sales AS (
    SELECT
        p.P_ID,
        p.PName,
        p.Category,
        SUM((p.Price * o.Qty) - o.Coupon_Discount) AS estimated_net_sales
    FROM Orders o
    JOIN Products p ON o.P_ID = p.P_ID
    GROUP BY p.P_ID, p.PName, p.Category
),
ranked_products AS (
    SELECT
        *,
        RANK() OVER (
            PARTITION BY Category
            ORDER BY estimated_net_sales DESC
        ) AS category_sales_rank
    FROM product_sales
)
SELECT *
FROM ranked_products
WHERE category_sales_rank <= 5
ORDER BY Category, category_sales_rank;

-- ---------------------------------------------------------------------------
-- Q24. What is the cumulative monthly estimated net sales?
-- ---------------------------------------------------------------------------
WITH monthly_sales AS (
    SELECT
        DATE_FORMAT(o.Order_Date, '%Y-%m') AS order_month,
        SUM((p.Price * o.Qty) - o.Coupon_Discount) AS monthly_net_sales
    FROM Orders o
    JOIN Products p ON o.P_ID = p.P_ID
    GROUP BY DATE_FORMAT(o.Order_Date, '%Y-%m')
)
SELECT
    order_month,
    ROUND(monthly_net_sales, 2) AS monthly_net_sales,
    ROUND(
        SUM(monthly_net_sales) OVER (ORDER BY order_month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
        2
    ) AS cumulative_net_sales
FROM monthly_sales
ORDER BY order_month;

-- ---------------------------------------------------------------------------
-- Q25. Which customers have registered but never placed an order?
-- ---------------------------------------------------------------------------
SELECT
    c.C_ID,
    c.CName,
    c.email,
    c.City,
    c.State,
    c.created_date
FROM Customers c
LEFT JOIN Orders o ON c.C_ID = o.C_ID
WHERE o.Or_ID IS NULL
ORDER BY c.created_date;

-- ---------------------------------------------------------------------------
-- Q26. Create a simple RFM-style customer segmentation using order history.
-- Recency is measured against the latest order date present in this dataset,
-- not the current date. Frequency = number of orders; Monetary = estimated
-- net spend. NTILE(4) creates quartile groups.
-- ---------------------------------------------------------------------------
WITH customer_rfm AS (
    SELECT
        c.C_ID,
        c.CName,
        MAX(o.Order_Date) AS last_order_date,
        DATEDIFF((SELECT MAX(Order_Date) FROM Orders), MAX(o.Order_Date)) AS recency_days,
        COUNT(o.Or_ID) AS frequency,
        SUM((p.Price * o.Qty) - o.Coupon_Discount) AS monetary_value
    FROM Customers c
    JOIN Orders o ON c.C_ID = o.C_ID
    JOIN Products p ON o.P_ID = p.P_ID
    GROUP BY c.C_ID, c.CName
),
rfm_scores AS (
    SELECT
        *,
        NTILE(4) OVER (ORDER BY recency_days DESC) AS recency_quartile,
        NTILE(4) OVER (ORDER BY frequency ASC) AS frequency_quartile,
        NTILE(4) OVER (ORDER BY monetary_value ASC) AS monetary_quartile
    FROM customer_rfm
)
SELECT
    C_ID,
    CName,
    recency_days,
    frequency,
    ROUND(monetary_value, 2) AS monetary_value,
    recency_quartile,
    frequency_quartile,
    monetary_quartile,
    CASE
        WHEN recency_quartile = 4 AND frequency_quartile >= 3 AND monetary_quartile >= 3
            THEN 'High Value / Active'
        WHEN recency_quartile >= 3 AND frequency_quartile >= 3
            THEN 'Loyal Customers'
        WHEN recency_quartile <= 2 AND frequency_quartile >= 3
            THEN 'At Risk - Previously Frequent'
        WHEN frequency_quartile = 1 AND monetary_quartile = 1
            THEN 'Low Engagement'
        ELSE 'Potential / Regular'
    END AS customer_segment
FROM rfm_scores
ORDER BY monetary_value DESC;

-- ---------------------------------------------------------------------------
-- END OF PROJECT QUERIES
-- ---------------------------------------------------------------------------
