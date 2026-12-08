-- Creating Database --
CREATE DATABASE Zepto;
USE zepto;
DROP TABLE zepto_orders;

SELECT * from zepto_orders LIMIT 5;

-- Adding id column --
ALTER TABLE zepto_orders
ADD id SERIAL PRIMARY KEY;

-- -----------------------------------------------------------Data Exploration ----------------------------------------------------------------------------------------

-- --------------------------count of rows--------------------------------
SELECT COUNT(*) FROM zepto_orders;

-- --------------------------null values----------------------------------
SELECT * FROM zepto_orders
WHERE category IS NULL
OR name IS NULL
OR mrp IS NULL
OR discountPercent IS NULL
OR availableQuantity IS NULL
OR discountedSellingPrice IS NULL
OR weightInGms IS NULL
OR outOfStock IS NULL
OR quantity IS NULL ;

-- -------------------------different product categories---------------------
SELECT DISTINCT category
FROM zepto_orders
ORDER BY category;

-- -------------------------out of stock vs in stock-------------------------
SELECT outOfStock, COUNT(id)
FROM zepto_orders
GROUP BY outOfStock;

-- ---------------------------------------------------------data cleaning-----------------------------------------------------------------------

-- --------------------------product with price=0---------------------
SET SQL_SAFE_UPDATES = 0;  -- to update the table without this updation will raise error
DELETE FROM zepto_orders
WHERE mrp=0;

-- -------------------------convert paise to rupees-------------------
UPDATE zepto_orders
SET mrp=mrp/100,
discountedSellingPrice=discountedSellingPrice/100;


-- ---------------------------------------------------Some business insights------------------------------------------------------------------

-- Q1. Find the top 10 best-value products based on the discount percentage.
SELECT DISTINCT name AS Product_Name,mrp AS MRP,discountPercent
FROM zepto_orders
ORDER BY discountPercent DESC, mrp DESC
LIMIT 10;

-- Q2.What are the Products with High MRP but Out of Stock
SELECT DISTINCT name AS Product_Name,mrp AS MRP
FROM zepto_orders
WHERE outOfStock='TRUE' AND mrp>300
ORDER BY MRP DESC;

-- Q3.Calculate Estimated Revenue for each category
SELECT Category, SUM(discountedSellingPrice*availableQuantity) AS Revenue
FROM zepto_orders
GROUP BY Category
ORDER BY Revenue DESC;

-- Q4. Find all products where MRP is greater than ₹500 and discount is less than 10%.
SELECT DISTINCT name AS Product_Name,mrp AS MRP, discountPercent
FROM zepto_orders
WHERE mrp>500 AND discountPercent<10
ORDER BY MRP DESC;

-- Q5. Identify the top 5 categories offering the highest average discount percentage.
SELECT Category, ROUND(AVG(discountPercent),2) AS Average_Discount
FROM zepto_orders
GROUP BY Category
ORDER BY Average_Discount DESC
LIMIT 5;

-- Q6. Find the price per gram for products above 100g and sort by best value.
SELECT DISTINCT name AS Product_Name, weightInGms,discountedSellingPrice,ROUND(discountedSellingPrice/weightInGms,2) AS Price_per_gram
FROM zepto_orders
WHERE weightInGms>=100
ORDER BY Price_per_gram DESC;

-- Q7.Group the products into categories like Low, Medium, Bulk.
SELECT DISTINCT name AS Product_Name,
CASE WHEN weightInGms<=1000 THEN 'Low'
WHEN weightInGms<=5000 AND weightInGms>1000 THEN 'Medium'
ELSE 'Bulk'
END AS Product_weight_category
FROM zepto_orders;

-- Q8.What is the Total Inventory Weight Per Category 
SELECT Category,ROUND(SUM(weightInGms*availableQuantity)/1000,2) AS Inventory_weight_kg
FROM zepto_orders
GROUP BY Category
ORDER BY Inventory_weight_kg;



