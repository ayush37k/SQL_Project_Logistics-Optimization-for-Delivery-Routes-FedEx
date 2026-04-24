select * from delivery_agents;
select * from orders;
select * from shipments;
select * from routes;
select * from warehouses;

-- [Task 1: Data Cleaning & Preparation]

-- 1.1 Identify and delete duplicate Order_ID or Shipment_ID records.
DELETE FROM shipments WHERE Shipment_ID IN (SELECT Shipment_ID FROM (
        SELECT Shipment_ID, ROW_NUMBER() OVER(PARTITION BY Shipment_ID ORDER BY Pickup_Date) as rn 
        FROM shipments) AS Duplicates WHERE rn > 1);
DELETE FROM orders WHERE Order_ID IN (SELECT Order_ID FROM (
        SELECT Order_ID, ROW_NUMBER() OVER(PARTITION BY Order_ID ORDER BY Order_Date) as rn 
        FROM orders) AS Duplicates WHERE rn > 1);
    
-- 1.2 Replace null or missing Delay_Hours values in the Shipments Table with the average 
-- delay for that Route_ID. 

UPDATE shipments s
JOIN (SELECT Route_ID, AVG(Delay_Hours) avg_d FROM shipments
 WHERE Delay_Hours IS NOT NULL GROUP BY Route_ID)
 AS r ON s.Route_ID = r.Route_ID SET s.Delay_Hours = r.avg_d
WHERE s.Delay_Hours IS NULL;

-- 1.3 Ensure that no Delivery_Date occurs before Pickup_Date

SELECT * FROM shipments WHERE Delivery_Date < Pickup_Date;

-- 1.4 Validate referential integrity between Orders, Routes, Warehouses, and Shipments. 

SELECT o.Order_ID FROM orders o 
LEFT JOIN routes r ON o.Route_ID = r.Route_ID 
WHERE r.Route_ID IS NULL;

SELECT o.Order_ID, o.Warehouse_ID
FROM orders o
LEFT JOIN warehouses w ON o.Warehouse_ID = w.Warehouse_ID
WHERE w.Warehouse_ID IS NULL;

SELECT s.Shipment_ID, s.Order_ID FROM shipments s
LEFT JOIN orders o ON s.Order_ID = o.Order_ID
WHERE o.Order_ID IS NULL;

SELECT s.Shipment_ID, s.Route_ID FROM shipments s
LEFT JOIN routes r ON s.Route_ID = r.Route_ID
WHERE r.Route_ID IS NULL;

SELECT s.Shipment_ID, s.Warehouse_ID FROM shipments s
LEFT JOIN warehouses w ON s.Warehouse_ID = w.Warehouse_ID
WHERE w.Warehouse_ID IS NULL;

SELECT s.Shipment_ID, s.Warehouse_ID FROM shipments s
LEFT JOIN warehouses w ON s.Warehouse_ID = w.Warehouse_ID
WHERE w.Warehouse_ID IS NULL;

-- [Task 2: Delivery Delay Analysis]

-- 2.1 Calculate delivery delay (in hours) for each shipment 

select Shipment_ID,timestampdiff(hour,Pickup_Date,Delivery_Date)
 delivery_delay_hours from shipments;

-- 2.2 Find the Top 10 delayed routes based on average delay hours. 
select Route_ID,round(avg(Delay_Hours),1) Avg_delay_hours from shipments
group by Route_ID order by Avg_delay_hours desc limit 10;

-- 2.3 Use SQL window functions to rank shipments 
-- by delay within each Warehouse_ID. 
select Shipment_ID,Warehouse_ID,Delay_Hours,
rank()over(partition by Warehouse_ID order by Delay_Hours
desc) Delay_Rank from shipments;

-- 2.4 Identify the average delay per Delivery_Type (Express / Standard)
--     to compare service-level efficiency.
select o.Delivery_Type,round(avg(s.Delay_Hours),1) Avg_delay
from orders o join shipments s
on o.Order_ID=s.Order_ID group by o.Delivery_Type;

-- [Task 3: Route Optimization Insights]

-- 3.1 Average transit time (in hours) across all shipments.
SELECT AVG(TIMESTAMPDIFF(HOUR, Pickup_Date, Delivery_Date))
 AS Avg_Transit_Time FROM shipments;
    
    
-- 3.2 Average delay (in hours) per route. 
select Route_ID,round(avg(Delay_Hours),1) Avg_delay
 from shipments group by Route_ID order by Avg_delay;

-- 3.3 Distance-to-time efficiency ratio 
SELECT Route_ID, Source_City, Destination_City,
 Distance_KM,Avg_Transit_Time_Hours,
round((Distance_KM / Avg_Transit_Time_Hours),1) Efficiency_Ratio
FROM routes ORDER BY Efficiency_Ratio DESC;

-- 3.4 Identify 3 routes with the worst efficiency ratio 
SELECT Route_ID, Source_City, Destination_City,
 Distance_KM,Avg_Transit_Time_Hours,
round((Distance_KM / Avg_Transit_Time_Hours),1) Efficiency_Ratio
FROM routes ORDER BY Efficiency_Ratio limit 3;

-- 3.5 Find routes with >20% of shipments delayed beyond expected transit time.

SELECT s.Route_ID,COUNT(s.Shipment_ID) AS Total_Shipments,SUM(CASE WHEN
TIMESTAMPDIFF(HOUR,s.Pickup_Date,s.Delivery_Date) > r.Avg_Transit_Time_Hours
THEN 1 ELSE 0 END) AS Delayed_Beyond_Expected_Count,(SUM(CASE WHEN
TIMESTAMPDIFF(HOUR,s.Pickup_Date,s.Delivery_Date) > r.Avg_Transit_Time_Hours
THEN 1 ELSE 0 END) * 100.0 / COUNT(s.Shipment_ID)) AS Delay_Percentage
FROM shipments s JOIN routes r ON s.Route_ID = r.Route_ID
GROUP BY s.Route_ID HAVING Delay_Percentage > 20
ORDER BY Delay_Percentage DESC;

-- [Task 4: Warehouse Performance]

-- 4.1 Find the top 3 warehouses with the highest
--     average delay in shipments dispatched. 

select Warehouse_ID,round(avg(Delay_Hours),1) Avg_delay from
shipments group by Warehouse_ID order by Avg_delay desc limit 3;

-- 4.2 Calculate total shipments vs delayed shipments for each warehouse.
select Warehouse_ID,count(Shipment_ID) total_shipments,
sum(case when Delay_Hours>0 then 1 else 0 end) delayed_shipments
from shipments group by Warehouse_ID;

-- 4.3 Use CTEs to identify warehouses where average 
--     delay exceeds the global average delay.
WITH GlobalAverage AS (SELECT ROUND(AVG(Delay_Hours),1) global_avg_delay
FROM shipments),WarehouseAverages AS (SELECT Warehouse_ID,ROUND(AVG(Delay_Hours),1)
warehouse_avg_delay FROM shipments GROUP BY Warehouse_ID) SELECT wa.Warehouse_ID,
wa.warehouse_avg_delay,ga.global_avg_delay FROM WarehouseAverages wa CROSS JOIN
GlobalAverage ga WHERE wa.warehouse_avg_delay > ga.global_avg_delay
ORDER BY wa.warehouse_avg_delay DESC;

-- 4.4 Rank all warehouses based on on-time delivery percentage. 
select Warehouse_ID,sum(case when Delay_Hours<=0 then 1 else 0 end)
*100/count(Shipment_ID) ontime_delivery_percentage,
rank() over(order by sum(case when Delay_Hours<=0 then 1 else 0 end)
*100/count(Shipment_ID) desc) performance_rank
from shipments group by Warehouse_ID order by performance_rank;
 
 -- [Task 5: Delivery Agent Performance]
 
 -- 5.1 Rank delivery agents (per route) by on-time delivery percentage.
 WITH AgentRouteStats AS (SELECT Agent_ID, Route_ID,
(SUM(CASE WHEN Delay_Hours <= 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(*)) On_Time_Rate
FROM shipments GROUP BY Agent_ID, Route_ID) SELECT Agent_ID,Route_ID,On_Time_Rate,
DENSE_RANK() OVER (PARTITION BY Route_ID ORDER BY On_Time_Rate DESC) 
as Agent_Rank_On_Route FROM AgentRouteStats;

-- 5.2 Find agents whose on-time % is below 85%.
select Agent_ID,count(Shipment_ID) total_shipments,
sum(case when Delay_Hours<=0 then 1 else 0 end)*100/count(*) On_Time_Rate
from shipments group by Agent_ID having On_Time_Rate<85;

-- 5.3 Compare the average rating and experience (in years)
--     of the top 5 vs bottom 5 agents using subqueries.

WITH AgentPerformance AS (SELECT Agent_ID,
(SUM(CASE WHEN Delay_Hours <= 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(*)) Rate
FROM shipments GROUP BY Agent_ID),
SortedAgents AS ( SELECT ap.Agent_ID,ap.Rate,da.Experience_Years,da.Avg_Rating
FROM AgentPerformance ap JOIN delivery_agents da ON ap.Agent_ID = da.Agent_ID)
(SELECT 'Top 5 Agents' AS Category, AVG(Experience_Years) Avg_Exp,
AVG(Avg_Rating) Avg_Rating FROM SortedAgents ORDER BY Rate DESC LIMIT 5)
UNION ALL(SELECT 'Bottom 5 Agents' AS Category, AVG(Experience_Years) Avg_Exp,
AVG(Avg_Rating) Avg_Rating FROM SortedAgents ORDER BY Rate ASC LIMIT 5);
 

-- [Task 6: Shipment Tracking Analytics.]

-- 6.1 For each shipment, display the latest status (Delivered, 
-- In Transit, or Returned) along with the latest Delivery_Date.
select Shipment_ID,Delivery_Status,Delivery_Date from shipments
order by Delivery_Date desc;

-- 6.2 Identify routes where the majority of shipments are still “In Transit” or “Returned”.
select Route_ID,count(Shipment_ID) total_shipments,
sum(case when Delivery_Status in("In Transit","Returned")then 1 else 0 end) Incomplete_shipments,
sum(case when Delivery_Status in("In Transit","Returned")then 1 else 0 end)*100/count(Shipment_ID) 
Incomplete_shipments_Percentage from shipments group by Route_ID having
Incomplete_shipments_Percentage>10 order by Incomplete_shipments_Percentage desc;

-- 6.3 Find the most frequent delay reasons  
select Delay_Reason,count(*) Frequency,round(avg(Delay_Hours),1)
Avg_delay_hours from shipments where Delay_Reason != 'None' 
group by Delay_Reason order by Frequency desc;

-- 6.4 Identify orders with exceptionally high delay 
-- (>120 hours) to investigate potential bottlenecks.
select Order_ID,round(sum(Delay_Hours),1) Total_delay 
from shipments group by Order_ID
having Total_delay>120 order by Total_delay desc;

-- [Task 7: Advanced KPI Reporting]

-- 7.1  Average Delivery Delay per Source_Country. 
select r.Source_Country,count(s.Shipment_ID) Total_shipments,
round(avg(s.Delay_Hours),2) Avg_delay,
round(sum(case when s.Delay_Hours<=0 then 1 else 0 end)
*100/count(s.Shipment_ID),1) On_time_percentage from routes r
 join shipments s on r.Route_ID=s.Route_ID group by
 r.Source_Country order by On_time_percentage desc;

-- 7.2  On-Time Delivery % 

SELECT COUNT(*) Total_Shipments,
SUM(CASE WHEN Delay_Hours <= 0 THEN 1 ELSE 0 END) On_Time_Count,
ROUND(SUM(CASE WHEN Delay_Hours <= 0 THEN 1 ELSE 0 END)*100.0/COUNT(*),1) 
On_Time_Delivery_Percentage FROM shipments;

-- 7.3  Average Delay (in hours) per Route_ID.

select Route_ID,round(avg(Delay_Hours),1) Avg_delay from
shipments group by Route_ID order by Avg_delay desc;

-- 7.4  Warehouse Utilization % = (Shipments_Handled / Capacity_per_day) * 100
select w.Warehouse_ID,w.Capacity_per_day,COUNT(s.Shipment_ID) Shipments_Handled,
(count(s.Shipment_ID) *100 / w.Capacity_per_day) Utilization_percentage
from warehouses w join shipments s on w.Warehouse_ID=s.Warehouse_ID group by 
w.Warehouse_ID,w.Capacity_per_day order by Utilization_percentage desc;

