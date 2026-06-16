-- Q1  Stored Procedures: Place Order & Customer Dashboard
-- Part A: sp_PlaceOrder

CREATE OR ALTER PROCEDURE sp_PlaceOrder
    @CustomerID INT,
    @ProductID INT,
    @Quantity INT,
    @OrderID INT OUTPUT,
    @RemStock INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS
        (
            SELECT 1 FROM Customers WHERE CustomerID = @CustomerID
        )
        BEGIN
            RAISERROR('Customer does not exist.',16,1);
            ROLLBACK TRANSACTION;
            RETURN;
        END

        IF NOT EXISTS
        (
            SELECT 1 FROM Products WHERE ProductID = @ProductID
        )
        BEGIN
            RAISERROR('Product does not exist.',16,1);
            ROLLBACK TRANSACTION;
            RETURN;
        END

        IF @Quantity <= 0
        BEGIN
            RAISERROR('Quantity must be greater than zero.',16,1);
            ROLLBACK TRANSACTION;
            RETURN;
        END

        DECLARE @Stock INT,
                @UnitPrice DECIMAL(10,2);

        SELECT @Stock = Stock,@UnitPrice = Price
        FROM Products
        WHERE ProductID = @ProductID;

        IF @Stock < @Quantity
        BEGIN
            RAISERROR('Insufficient stock.',16,1);
            ROLLBACK TRANSACTION;
            RETURN;
        END

        INSERT INTO Orders(CustomerID,OrderDate,TotalAmount,Status)
        VALUES(@CustomerID, GETDATE(), @UnitPrice * @Quantity,'Pending');
        SET @OrderID = SCOPE_IDENTITY();
        INSERT INTO OrderItems(OrderID,ProductID,Quantity,UnitPrice)
        VALUES(@OrderID,@ProductID,@Quantity,@UnitPrice);

        UPDATE Products SET Stock = Stock - @Quantity WHERE ProductID = @ProductID;

        SELECT @RemStock = Stock FROM Products WHERE ProductID = @ProductID;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        RAISERROR(ERROR_MESSAGE(),16,1);
    END CATCH
END;
-- Usage:
DECLARE @OrdID INT DECLARE @RemStock INT;
EXEC sp_PlaceOrder
    @CustomerID = 5,
    @ProductID  = 12,
    @Quantity   = 2,
    @OrderID    = @OrdID    OUTPUT,
    @RemStock   = @RemStock OUTPUT;
SELECT @OrdID AS NewOrderID, @RemStock AS RemainingStock;

--Part B: sp_CustomerDashboard
CREATE OR ALTER PROCEDURE sp_CustomerDashboard
    @CustomerID INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        C.CustomerID, C.FullName,C.Email, C.City,C.Tier, C.JoinDate,
        COUNT(DISTINCT O.OrderID)  AS TotalOrders,
        ISNULL(SUM(O.TotalAmount), 0) AS TotalSpent
    FROM Customers C
    LEFT JOIN Orders O ON O.CustomerID = C.CustomerID
    WHERE C.CustomerID = @CustomerID
    GROUP BY C.CustomerID, C.FullName, C.Email, C.City, C.Tier, C.JoinDate;
    SELECT O.OrderID,O.OrderDate,O.TotalAmount,O.Status
    FROM Orders O
    WHERE O.CustomerID = @CustomerID
    ORDER BY O.OrderDate DESC;
   
   SELECT  R.ReviewID, P.Name AS ProductName,R.Rating, R.ReviewDate, R.Comment
    FROM Reviews R
    JOIN Products P ON P.ProductID = R.ProductID
    WHERE R.CustomerID = @CustomerID
    ORDER BY R.ReviewDate DESC;
END;


-- Usage:
EXEC sp_CustomerDashboard @CustomerID = 5;


--Q2 — Dynamic Filtering & JSON Input

--Part A: sp_SearchProducts

CREATE OR ALTER PROCEDURE sp_SearchProducts
    @CategoryID INT = NULL,
    @MinPrice   DECIMAL(10,2) = NULL,
    @MaxPrice   DECIMAL(10,2) = NULL,
    @MinRating  DECIMAL(3,2)  = NULL,
    @IsActive   BIT= NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT P.ProductID, P.Name, C.Name AS CategoryName,P.Price, P.Stock,P.Rating,P.IsActive
    FROM Products P
    JOIN Categories C ON C.CategoryID = P.CategoryID
    WHERE
        (@CategoryID IS NULL OR P.CategoryID = @CategoryID)
        AND (@MinPrice  IS NULL OR P.Price  >= @MinPrice)
        AND (@MaxPrice  IS NULL OR P.Price  <= @MaxPrice)
        AND (@MinRating IS NULL OR P.Rating >= @MinRating)
        AND (@IsActive  IS NULL OR P.IsActive = @IsActive);
END;

-- Usage:
EXEC sp_SearchProducts
    @CategoryID = 3,
    @MinRating  = 4.0,
    @IsActive   = 1;

-- Part B: sp_BulkImportOrders

CREATE OR ALTER PROCEDURE sp_BulkImportOrders
    @OrderJSON NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @InsertedCount INT = 0;
    DECLARE @FailedCount   INT = 0;
    DECLARE @FailedLog TABLE (
        CustomerID INT,
        ProductID  INT,
        Qty        INT,
        Price      DECIMAL(10,2),
        Reason     NVARCHAR(300)
    );
    DECLARE @Parsed TABLE (
        CustomerID INT,
        ProductID  INT,
        Qty        INT,
        Price      DECIMAL(10,2)
    );

    INSERT INTO @Parsed (CustomerID, ProductID, Qty, Price)
    SELECT
        CustomerID,ProductID,Qty,Price
    FROM OPENJSON(@OrderJSON)
    WITH ( CustomerID INT '$.CustomerID',
        ProductID  INT    '$.ProductID',
        Qty        INT    '$.Qty',
        Price      DECIMAL(10,2) '$.Price'
    );
    DECLARE @CID INT, @PID INT, @Qty INT, @Price DECIMAL(10,2);
    DECLARE @Stock INT;

    DECLARE cur CURSOR FOR 
    SELECT CustomerID, ProductID, Qty, Price FROM @Parsed;

    OPEN cur;
    FETCH NEXT FROM cur INTO @CID, @PID, @Qty, @Price;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM Customers WHERE CustomerID = @CID)
        BEGIN
            INSERT INTO @FailedLog VALUES (@CID, @PID, @Qty, @Price, 'CustomerID not found');
            SET @FailedCount += 1;
        END
        ELSE IF NOT EXISTS (SELECT 1 FROM Products WHERE ProductID = @PID)
        BEGIN
            INSERT INTO @FailedLog VALUES (@CID, @PID, @Qty, @Price, 'ProductID not found');
            SET @FailedCount += 1;
        END
        ELSE
        BEGIN
            SELECT @Stock = Stock FROM Products WHERE ProductID = @PID;
            IF @Stock < @Qty
            BEGIN
                INSERT INTO @FailedLog VALUES (@CID, @PID, @Qty, @Price, 'Insufficient stock');
                SET @FailedCount += 1;
            END
            ELSE
            BEGIN
                INSERT INTO Orders (CustomerID, OrderDate, TotalAmount, Status)
                VALUES (@CID, GETDATE(), @Price * @Qty, 'Pending');

                DECLARE @NewOID INT = SCOPE_IDENTITY();
                INSERT INTO OrderItems (OrderID, ProductID, Quantity, UnitPrice)
                VALUES (@NewOID, @PID, @Qty, @Price);
                UPDATE Products SET Stock = Stock - @Qty WHERE ProductID = @PID;
                SET @InsertedCount += 1;
            END
        END

        FETCH NEXT FROM cur INTO @CID, @PID, @Qty, @Price;
    END
    CLOSE cur;
    DEALLOCATE cur;
    SELECT @InsertedCount AS InsertedCount, @FailedCount AS FailedCount;
    SELECT * FROM @FailedLog;
END;


-- Usage:
EXEC sp_BulkImportOrders @OrderJSON = N'[
  {"CustomerID":1,"ProductID":5,"Qty":2,"Price":499},
  {"CustomerID":99,"ProductID":5,"Qty":1,"Price":499},
  {"CustomerID":2,"ProductID":3,"Qty":1,"Price":250}
]';

-- Q3 (6 Marks) — Transactions: TRY-CATCH, ROLLBACK & Savepoints

-- Part A: sp_AtomicOrder

CREATE OR ALTER PROCEDURE sp_AtomicOrder
    @CustomerID INT,
    @ProductID  INT,
    @Quantity   INT,
    @UnitPrice  DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY
        INSERT INTO Orders (CustomerID, OrderDate, TotalAmount, Status)
        VALUES (@CustomerID, GETDATE(), @UnitPrice * @Quantity, 'Pending');
        DECLARE @OID INT = SCOPE_IDENTITY();
        INSERT INTO OrderItems (OrderID, ProductID, Quantity, UnitPrice)
        VALUES (@OID, @ProductID, @Quantity, @UnitPrice);
        UPDATE Products SET Stock = Stock - @Quantity  WHERE ProductID = @ProductID;
        IF (SELECT Stock FROM Products WHERE ProductID = @ProductID) < 0
        BEGIN
            RAISERROR('Stock cannot go negative.', 16, 1);
        END
        COMMIT TRANSACTION;
        PRINT 'Order placed successfully. OrderID = ' + CAST(@OID AS VARCHAR);
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        PRINT 'Error: ' + ERROR_MESSAGE();
    END CATCH
END;

-- Usage:
EXEC sp_AtomicOrder
    @CustomerID = 3,
    @ProductID  = 7,
    @Quantity   = 2,
    @UnitPrice  = 599.00;

-- Part B: Savepoint Demo

BEGIN TRANSACTION;
    UPDATE Products SET Price = Price * 1.10 WHERE CategoryID = 2;
    SAVE TRANSACTION sp1;
    UPDATE Products SET Price = Price * 1.05 WHERE CategoryID = 3;
    SAVE TRANSACTION sp2;
    BEGIN TRY
        UPDATE Products SET Price = -1;
        IF EXISTS (SELECT 1 FROM Products WHERE Price < 0)
            RAISERROR('Price cannot be negative.', 16, 1);
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION sp2;
        PRINT 'Rolled back to sp2. CategoryID=2 update preserved.';
    END CATCH

COMMIT;

-- Q4  — Indexes: Non-Clustered & Composite
CREATE NONCLUSTERED INDEX IX_Orders_CustomerID_Date
ON Orders (CustomerID, OrderDate DESC)
INCLUDE (OrderID, TotalAmount, Status);

SET STATISTICS IO ON;
SELECT OrderID, OrderDate, TotalAmount, Status
FROM   Orders
WHERE  CustomerID = 42
ORDER  BY OrderDate DESC;

CREATE NONCLUSTERED INDEX IX_Orders_Status_Date
ON Orders (Status, OrderDate)
INCLUDE (CustomerID, TotalAmount);

SELECT C.FullName, C.City,
    COUNT(O.OrderID)      AS Orders,
    SUM(O.TotalAmount)    AS Revenue
FROM Orders O
JOIN Customers C ON C.CustomerID = O.CustomerID
WHERE O.Status    = 'Delivered'
  AND O.OrderDate >= '2025-01-01'
  AND C.City IN ('Delhi', 'Mumbai')
GROUP BY C.FullName, C.City
ORDER BY Revenue DESC;

-- Q5  — Scalar & Table-Valued Functions

-- Part A: fn_GetDiscountedPrice (Scalar)

CREATE OR ALTER FUNCTION fn_GetDiscountedPrice
(
    @Price DECIMAL(10,2),
    @Tier  VARCHAR(20)
)
RETURNS DECIMAL(10,2)
AS
BEGIN
    RETURN CASE @Tier
        WHEN 'Platinum' THEN @Price * 0.80
        WHEN 'Gold'     THEN @Price * 0.85
        WHEN 'Silver'   THEN @Price * 0.90
        ELSE                 @Price        
    END;
END;


-- Usage:
SELECT
    ProductID,
    Name,
    Price,
    dbo.fn_GetDiscountedPrice(Price, 'Gold') AS DiscountedPrice
FROM Products
WHERE CategoryID = 2 AND IsActive = 1;


-- Part B: fn_LoyaltyYears (Scalar)

CREATE OR ALTER FUNCTION fn_LoyaltyYears
(
    @JoinDate DATE
)
RETURNS INT
AS
BEGIN
    RETURN DATEDIFF(YEAR, @JoinDate, GETDATE()) - CASE
               WHEN MONTH(@JoinDate) > MONTH(GETDATE())
                 OR (MONTH(@JoinDate) = MONTH(GETDATE()) AND DAY(@JoinDate) > DAY(GETDATE()))
               THEN 1
               ELSE 0
           END;
END;
-- Usage:
SELECT
    FullName,
    dbo.fn_LoyaltyYears(JoinDate) AS YearsAsCustomer
FROM Customers
WHERE dbo.fn_LoyaltyYears(JoinDate) >= 2;


-- Part C: fn_CustomerOrders (Inline TVF)

CREATE OR ALTER FUNCTION fn_CustomerOrders
(
    @CustomerID INT,
    @FromDate   DATE,
    @ToDate     DATE
)
RETURNS TABLE
AS
RETURN
(
    SELECT O.OrderID, O.OrderDate,P.Name    AS ProductName, OI.Quantity,OI.UnitPrice, OI.Quantity * OI.UnitPrice AS LineTotal,O.Status AS OrderStatus
    FROM Orders O
    JOIN OrderItems OI ON OI.OrderID   = O.OrderID
    JOIN Products P    ON P.ProductID  = OI.ProductID
    WHERE O.CustomerID = @CustomerID
      AND O.OrderDate BETWEEN @FromDate AND @ToDate
);

-- Usage:
SELECT *
FROM dbo.fn_CustomerOrders(5, '2025-01-01', '2025-12-31')
WHERE LineTotal > 500
ORDER BY OrderDate DESC;

--Q6 (6 Marks) — Multi-Statement TVF: Top Reviewed Products by Category
CREATE OR ALTER FUNCTION fn_TopProductsByCategory
(
    @CategoryID INT,
    @TopN       INT
)
RETURNS @Result TABLE
(
    ProductID    INT,
    Name         VARCHAR(200),
    Price        DECIMAL(10,2),
    AvgRating    DECIMAL(5,2),
    TotalReviews INT,
    RatingLabel  VARCHAR(20)
)
AS
BEGIN
    INSERT INTO @Result (ProductID, Name, Price, AvgRating, TotalReviews, RatingLabel)
    SELECT TOP (@TopN)  P.ProductID,P.Name,P.Price,
        CAST(AVG(CAST(R.Rating AS DECIMAL(5,2))) AS DECIMAL(5,2)) AS AvgRating,
        COUNT(R.ReviewID) AS TotalReviews,
        CASE
            WHEN AVG(CAST(R.Rating AS DECIMAL(5,2))) >= 4.5 THEN 'Excellent'
            WHEN AVG(CAST(R.Rating AS DECIMAL(5,2))) >= 3.5 THEN 'Good'
            ELSE 'Average'
        END AS RatingLabel
    FROM Products P
    JOIN Reviews R ON R.ProductID = P.ProductID
    WHERE P.CategoryID = @CategoryID
    GROUP BY P.ProductID, P.Name, P.Price
    HAVING COUNT(R.ReviewID) >= 1
    ORDER BY AVG(CAST(R.Rating AS DECIMAL(5,2))) DESC;

    RETURN;
END;


-- Usage:
SELECT * FROM fn_TopProductsByCategory(3, 5);

--Q7  — CTEs: Regular & Recursive
-- Part A: Regular CTE — Top Customers by Revenue
WITH CustomerRevenue AS (
    SELECT O.CustomerID,COUNT(O.OrderID) AS TotalOrders,SUM(O.TotalAmount) AS Revenue,
    ROW_NUMBER() OVER (ORDER BY SUM(O.TotalAmount) DESC) AS RowNum
    FROM Orders O
    WHERE O.Status = 'Delivered'
    GROUP BY O.CustomerID
    HAVING COUNT(O.OrderID) >= 3
)
SELECT TOP 10 CR.RowNum,C.FullName,C.City,C.Tier,CR.Revenue
FROM CustomerRevenue CR
JOIN Customers C ON C.CustomerID = CR.CustomerID
ORDER BY CR.Revenue DESC;

-- Part B: Recursive CTE — Category Hierarchy
DECLARE @RootCategoryID INT = 1; 
WITH CategoryHierarchy AS ( SELECT CategoryID, Name, ParentID, 0  AS Level,
CAST(Name AS NVARCHAR(MAX)) AS FullPath
FROM Categories WHERE CategoryID = @RootCategoryID
UNION ALL
    SELECT
        C.CategoryID, C.Name,C.ParentID,CH.Level + 1,
        CAST(CH.FullPath + ' > ' + C.Name AS NVARCHAR(MAX))
    FROM Categories C
    INNER JOIN CategoryHierarchy CH ON CH.CategoryID = C.ParentID
)
SELECT
    CategoryID,Name,Level,FullPath
FROM CategoryHierarchy
ORDER BY Level, Name;


-- Q8 (6 Marks) — Temp Tables & Table Variables
-- Part A: Multi-Step Sales Report with Temp Table
SELECT CustomerID,COUNT(OrderID)   AS TotalOrders,SUM(TotalAmount) AS Revenue
INTO #CustomerStats
FROM Orders
WHERE Status = 'Delivered'
GROUP BY CustomerID;

SELECT
    C.FullName, C.City,C.Tier, CS.TotalOrders,CS.Revenue,
    CASE
        WHEN CS.Revenue > 10000 THEN 'High Value'
        WHEN CS.Revenue >= 5000 THEN 'Mid Value'
        ELSE 'Low Value'
    END AS ValueSegment
FROM #CustomerStats CS
JOIN Customers C ON C.CustomerID = CS.CustomerID
ORDER BY CS.Revenue DESC;

DROP TABLE #CustomerStats;


--Part B: Active Customers — Temp Table vs Table Variable

CREATE TABLE #ActiveCustomers (
    CustomerID   INT,
    TotalOrders  INT,
    TotalSpending DECIMAL(12,2)
);

INSERT INTO #ActiveCustomers (CustomerID, TotalOrders, TotalSpending)
SELECT CustomerID,COUNT(OrderID)   AS TotalOrders,SUM(TotalAmount) AS TotalSpending
FROM Orders
WHERE OrderDate >= DATEADD(MONTH, -6, GETDATE())
GROUP BY CustomerID
HAVING COUNT(OrderID) >= 2;

SELECT C.FullName, A.TotalOrders, A.TotalSpending
FROM #ActiveCustomers A
JOIN Customers C ON C.CustomerID = A.CustomerID;

DROP TABLE #ActiveCustomers;

-- (b) Using Table Variable
DECLARE @ActiveCustomers TABLE (
    CustomerID   INT,
    TotalOrders  INT,
    TotalSpending DECIMAL(12,2)
);

INSERT INTO @ActiveCustomers (CustomerID, TotalOrders, TotalSpending)
SELECT
    CustomerID, COUNT(OrderID),SUM(TotalAmount)
FROM Orders
WHERE OrderDate >= DATEADD(MONTH, -6, GETDATE())
GROUP BY CustomerID
HAVING COUNT(OrderID) >= 2;
SELECT C.FullName, A.TotalOrders, A.TotalSpending
FROM @ActiveCustomers A
JOIN Customers C ON C.CustomerID = A.CustomerID;

-- Q9 (6 Marks) — Query Optimization

-- Part A: Four Performance Problems in the Slow Query
SELECT * FROM Orders
WHERE YEAR(OrderDate) = 2025
  AND CustomerID IN (
    SELECT CustomerID FROM Customers WHERE City = 'Mumbai')
  AND TotalAmount > (
    SELECT AVG(TotalAmount) FROM Orders)
ORDER BY TotalAmount DESC;
WITH AvgOrder AS (
    SELECT AVG(TotalAmount) AS AvgAmount FROM Orders
),
MumbaiOrders AS (
    SELECT
        O.OrderID,O.CustomerID,O.OrderDate,O.TotalAmount, O.Status,C.FullName, C.City
    FROM Orders O
    JOIN Customers C ON C.CustomerID = O.CustomerID
    CROSS JOIN AvgOrder AO
    WHERE C.City = 'Mumbai'
      AND O.OrderDate >= '2025-01-01'
      AND O.OrderDate <  '2026-01-01'
      AND O.TotalAmount > AO.AvgAmount
)
SELECT OrderID, CustomerID, FullName, City, OrderDate, TotalAmount, Status
FROM MumbaiOrders
ORDER BY TotalAmount DESC;


--Index to speed up the rewrite

CREATE NONCLUSTERED INDEX IX_Orders_Date_Amount
ON Orders (OrderDate, TotalAmount)
INCLUDE (CustomerID, Status);


-- Part C: Rewrite Correlated Subquery with ROW_NUMBER()

SELECT C.CustomerID, C.FullName,
    (SELECT TOP 1 OrderID
     FROM Orders O
     WHERE O.CustomerID = C.CustomerID
     ORDER BY OrderDate DESC) AS LatestOrderID
FROM Customers C;
WITH RankedOrders AS (
    SELECT
        CustomerID, OrderID,
        ROW_NUMBER() OVER (PARTITION BY CustomerID ORDER BY OrderDate DESC) AS rn
    FROM Orders
)
SELECT
    C.CustomerID, C.FullName,RO.OrderID AS LatestOrderID
FROM Customers C
LEFT JOIN RankedOrders RO ON RO.CustomerID = C.CustomerID AND RO.rn = 1;



--Q10 (7 Marks) — Window Functions: Ranking, Running Totals

-- Part A: ROW_NUMBER, RANK, DENSE_RANK per City

SELECT
    C.FullName,C.City,O.TotalAmount,
    ROW_NUMBER()  OVER (PARTITION BY C.City ORDER BY O.TotalAmount DESC) AS RowNum,
    RANK()        OVER (PARTITION BY C.City ORDER BY O.TotalAmount DESC) AS Rnk,
    DENSE_RANK()  OVER (PARTITION BY C.City ORDER BY O.TotalAmount DESC) AS DenseRnk
FROM Orders O
JOIN Customers C ON C.CustomerID = O.CustomerID;

-- Part B: Running Total & 3-Order Moving Average for CustomerID = 5
SELECT
    OrderDate,TotalAmount, SUM(TotalAmount) OVER (PARTITION BY CustomerID ORDER BY OrderDate
    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningTotal,
    AVG(TotalAmount) OVER (
        PARTITION BY CustomerID
        ORDER BY OrderDate
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ) AS MovingAvg3
FROM Orders
WHERE CustomerID = 5
ORDER BY OrderDate;



--Q11 (6 Marks) — LAG/LEAD & NTILE

-- Part A: LAG/LEAD — MoM Change

SELECT * FROM (
    SELECT
        CustomerID,OrderDate, TotalAmount,
        LAG(TotalAmount)  OVER (PARTITION BY CustomerID ORDER BY OrderDate) AS PrevOrderAmt,
        LEAD(TotalAmount) OVER (PARTITION BY CustomerID ORDER BY OrderDate) AS NextOrderAmt,
        TotalAmount - LAG(TotalAmount) OVER (PARTITION BY CustomerID ORDER BY OrderDate) AS MoMChange,
        CASE
            WHEN TotalAmount < LAG(TotalAmount) OVER (PARTITION BY CustomerID ORDER BY OrderDate)
            THEN 'Decreased'
            WHEN TotalAmount > LAG(TotalAmount) OVER (PARTITION BY CustomerID ORDER BY OrderDate)
            THEN 'Increased'
            ELSE 'No Change'
        END AS ChangeLabel
    FROM Orders
) AS Labeled
WHERE ChangeLabel = 'Decreased'
ORDER BY CustomerID, OrderDate;
-- Part B: NTILE(4) — Spending Quartiles
WITH Spending AS (
    SELECT
        CustomerID, SUM(TotalAmount) AS TotalSpent
    FROM Orders
    WHERE Status = 'Delivered'
    GROUP BY CustomerID
)
SELECT
    C.CustomerID,C.FullName,C.Tier,S.TotalSpent,
    NTILE(4) OVER (ORDER BY S.TotalSpent DESC) AS Quartile,
    CASE
        WHEN NTILE(4) OVER (ORDER BY S.TotalSpent DESC) IN (1, 2) THEN 1
        ELSE 0
    END AS DiscountEligible
FROM Spending S
JOIN Customers C ON C.CustomerID = S.CustomerID;


--Q12 (6 Marks) — Pagination: OFFSET-FETCH & Keyset

-- Part A: sp_GetProductPage (OFFSET-FETCH)

CREATE OR ALTER PROCEDURE sp_GetProductPage
    @PageNum      INT,
    @PageSize     INT,
    @CategoryID   INT = NULL,
    @TotalRecords INT OUTPUT,
    @TotalPages   INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT @TotalRecords = COUNT(*) FROM Products
    WHERE IsActive = 1
      AND (@CategoryID IS NULL OR CategoryID = @CategoryID);
    SET @TotalPages = CEILING(CAST(@TotalRecords AS FLOAT) / @PageSize);
    SELECT
        ProductID,Name, Price,Stock,Rating
    FROM Products
    WHERE IsActive = 1
      AND (@CategoryID IS NULL OR CategoryID = @CategoryID)
    ORDER BY Name
    OFFSET (@PageNum - 1) * @PageSize ROWS
    FETCH NEXT @PageSize ROWS ONLY;
END;
-- Usage:
DECLARE @Total INT, @Pages INT;
EXEC sp_GetProductPage
    @PageNum      = 2,
    @PageSize     = 5,
    @CategoryID   = 3,
    @TotalRecords = @Total OUTPUT,
    @TotalPages   = @Pages OUTPUT;
SELECT @Total AS TotalRecords, @Pages AS TotalPages;


-- Part B: sp_GetOrdersKeyset (Keyset Pagination)
CREATE OR ALTER PROCEDURE sp_GetOrdersKeyset
    @LastOrderID INT = 0,
    @PageSize    INT = 10
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (@PageSize) OrderID,CustomerID,OrderDate, TotalAmount,Status
    FROM Orders
    WHERE OrderID > @LastOrderID
    ORDER BY OrderID;
END;

EXEC sp_GetOrdersKeyset @LastOrderID = 0,  @PageSize = 10;
EXEC sp_GetOrdersKeyset @LastOrderID = 87, @PageSize = 10;

-- Q13 — MERGE Statement
-- Part A: Sync OrderStaging → Orders
IF OBJECT_ID('OrderMergeLog') IS NULL
    CREATE TABLE OrderMergeLog (
        LogID        INT IDENTITY PRIMARY KEY,
        MergeAction  VARCHAR(10),
        OrderID      INT,
        OldAmount    DECIMAL(12,2),
        NewAmount    DECIMAL(12,2),
        LoggedAt     DATETIME DEFAULT GETDATE()
    );
BEGIN TRY
    BEGIN TRANSACTION;

    MERGE INTO Orders AS T
    USING OrderStaging AS S
    ON T.CustomerID = S.CustomerID
       AND CAST(T.OrderDate AS DATE) = CAST(S.OrderDate AS DATE)

    WHEN MATCHED THEN
        UPDATE SET T.TotalAmount = S.UnitPrice * S.Quantity

    WHEN NOT MATCHED BY TARGET THEN
        INSERT (CustomerID,  OrderDate, TotalAmount, Status)
        VALUES (S.CustomerID, S.OrderDate, S.UnitPrice * S.Quantity, 'Pending')

    OUTPUT
        $action,
        ISNULL(inserted.OrderID, deleted.OrderID),
        deleted.TotalAmount,
        inserted.TotalAmount
    INTO OrderMergeLog (MergeAction, OrderID, OldAmount, NewAmount);

    COMMIT TRANSACTION;
    PRINT 'MERGE completed successfully.';
END TRY
BEGIN CATCH
    ROLLBACK TRANSACTION;
    PRINT 'MERGE failed: ' + ERROR_MESSAGE();
END CATCH;

SELECT * FROM OrderMergeLog;
--Part B: sp_SyncProductCatalog (JSON + Soft-Delete)
IF OBJECT_ID('ProductAuditLog') IS NULL
    CREATE TABLE ProductAuditLog (
        LogID      INT IDENTITY PRIMARY KEY,
        Action     VARCHAR(20),
        ProductID  INT,
        ChangedAt  DATETIME DEFAULT GETDATE()
    );
CREATE OR ALTER PROCEDURE sp_SyncProductCatalog
    @ProductJSON NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Incoming TABLE (
        ProductID INT,
        Name      VARCHAR(200),
        Price     DECIMAL(10,2)
    );
    INSERT INTO @Incoming (ProductID, Name, Price)
    SELECT ProductID, Name, Price
    FROM OPENJSON(@ProductJSON)
    WITH (
        ProductID INT         '$.ProductID',
        Name      VARCHAR(200)'$.Name',
        Price     DECIMAL(10,2)'$.Price'
    );
    MERGE INTO Products AS T
    USING @Incoming AS S ON T.ProductID = S.ProductID AND S.ProductID <> 0
    WHEN MATCHED THEN UPDATE SET T.Name  = S.Name,  T.Price = S.Price
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (Name, Price, Stock, IsActive) VALUES (S.Name, S.Price, 0, 1)
    WHEN NOT MATCHED BY SOURCE THEN
        UPDATE SET T.IsActive = 0  
    OUTPUT
        $action,
        COALESCE(inserted.ProductID, deleted.ProductID),
        GETDATE()
    INTO ProductAuditLog (Action, ProductID, ChangedAt);
    PRINT 'Product catalog synced.';
END;


-- Usage:
EXEC sp_SyncProductCatalog @ProductJSON = N'[
  {"ProductID":3,"Name":"Phone X","Price":999},
  {"ProductID":0,"Name":"New Tab","Price":499}
]';

SELECT * FROM ProductAuditLog;


--Q14 (5 Marks) — Views: Updatable & Aggregated
--Part A: vw_ActiveProducts (Updatable)

CREATE OR ALTER VIEW vw_ActiveProducts
AS
SELECT
    P.ProductID,P.Name,C.Name AS CategoryName,P.Price,P.Stock,P.Rating,P.CategoryID
FROM Products P
JOIN Categories C ON C.CategoryID = P.CategoryID
WHERE P.IsActive = 1
WITH CHECK OPTION;

SELECT * FROM vw_ActiveProducts WHERE CategoryName = 'Electronics';

UPDATE vw_ActiveProducts
SET Price = 1299.00
WHERE ProductID = 8;
-- Part B: vw_CategorySalesSummary (Aggregated)

CREATE OR ALTER VIEW vw_CategorySalesSummary
AS
    SELECT
        C.Name                         AS CategoryName,
        COUNT(DISTINCT O.OrderID)      AS TotalOrders,
        SUM(OI.Quantity)               AS TotalUnitsSold,
        SUM(OI.Quantity * OI.UnitPrice)AS TotalRevenue,
        AVG(O.TotalAmount)             AS AvgOrderValue
    FROM Categories C
    JOIN Products  P  ON P.CategoryID  = C.CategoryID
    JOIN OrderItems OI ON OI.ProductID  = P.ProductID
    JOIN Orders    O  ON O.OrderID     = OI.OrderID
    GROUP BY C.Name;


-- Usage:
SELECT * FROM vw_CategorySalesSummary
WHERE TotalRevenue > 100000;

-- Q15 (5 Marks) — Constraints: CHECK, UNIQUE, DEFAULT, Foreign Key

ALTER TABLE Products
ADD CONSTRAINT chk_ProductPrice
CHECK (Price > 0 AND Stock >= 0);

ALTER TABLE Reviews
ADD CONSTRAINT chk_ReviewRating
CHECK (Rating BETWEEN 1 AND 5);

ALTER TABLE Reviews
ADD CONSTRAINT uq_CustomerReview
UNIQUE (ProductID, CustomerID);

ALTER TABLE Orders
ADD CONSTRAINT df_OrderStatus
DEFAULT 'Pending' FOR Status;

INSERT INTO Products (Name, CategoryID, Price, Stock)
VALUES ('Widget', 1, -50, 10);
INSERT INTO Reviews (ProductID, CustomerID, Rating, Comment)
VALUES (1, 1, 6, 'Too good!');
INSERT INTO Reviews (ProductID, CustomerID, Rating, Comment)
VALUES (1, 1, 4, 'Nice');
INSERT INTO Reviews (ProductID, CustomerID, Rating, Comment)
VALUES (1, 1, 5, 'Amazing!');
INSERT INTO Orders (CustomerID, OrderDate, TotalAmount)
VALUES (1, GETDATE(), 500.00);
SELECT TOP 1 Status FROM Orders ORDER BY OrderID DESC; 
