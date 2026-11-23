# SQL Exercises

Database: e-commerce (PostgreSQL). Available tables: `customers`, `customer_addresses`,
`categories`, `products`, `orders`, `order_items`.

## Level 1: Basics (SELECT, WHERE, ORDER BY)

1. List all products with their name and price.
2. List products priced above 1000.
3. List customers ordered by last name (A to Z).
4. List customers whose email contains "silva".
5. Show the 3 cheapest products. *(hint: `ORDER BY` + `LIMIT`)*
6. List orders placed in November 2026. *(hint: `created_at >= ... AND created_at < ...`)*
7. List categories that have no parent. *(hint: `IS NULL`)*

## Level 2: Aggregations (COUNT, SUM, AVG, GROUP BY)

8. How many customers are there?
9. What is the average product price?
10. How many orders are there in each status?
11. What is the total value of all non-cancelled orders?
12. What are the most expensive and the cheapest products? *(hint: `MAX` and `MIN`)*
13. What is the average order value (ticket size) of delivered orders?

## Level 3: JOINs

14. List each product with its category name.
15. List each order with the customer's name.
16. List the items of each order with product name, quantity and unit price.
17. Show the total spent per customer (excluding cancelled orders), from highest to lowest.
18. List customers who have never placed an order. *(hint: `LEFT JOIN` + `IS NULL`)*
19. List customers with no registered address.
20. Show each category with its parent category name. *(self join)*

## Level 4: Multiple JOINs + aggregation

21. How many units of each product were sold? *(hint: `SUM(quantity)`)*
22. What is the revenue (`quantity * unit_price`) per category?
23. For each order, show the customer name and the total number of items.
24. List customers who spent more than 2000 in total. *(hint: `HAVING`)*
25. For each delivered order, show customer, city and total. *(watch out for customers with 2 addresses)*

## Level 5: Challenges

26. List products that were never sold.
27. Check whether each order's `total_amount` matches the sum of its items. Which ones don't?
28. Which customer bought the most expensive product?
29. Which parent category generated the most revenue? *(hint: join `categories` twice and sum by parent)*