
-- DATABASE: E-Commerce Platform
CREATE DATABASE EcommerceDB;
USE EcommerceDB;
-- 1. Customers Table
CREATE TABLE Customers
(
   CustomerID INT PRIMARY KEY IDENTITY(1,1),
   FullName VARCHAR(150),
    Email VARCHAR(200) UNIQUE,
    City VARCHAR(100),
    JoinDate DATE DEFAULT GETDATE(),
    Tier VARCHAR(20) DEFAULT 'Standard'
);

-- 2. Categories Table
CREATE TABLE Categories
(
CategoryID INT PRIMARY KEY IDENTITY(1,1),
Name VARCHAR(100),
ParentID INT NULL,
CONSTRAINT FK_Category_Parent
FOREIGN KEY (ParentID)
REFERENCES Categories(CategoryID)
);

-- 3. Products Table
CREATE TABLE Products
(
    ProductID INT PRIMARY KEY IDENTITY(1,1),
    Name VARCHAR(200),
    CategoryID INT,
    Price DECIMAL(10,2),
    Stock INT DEFAULT 0,
    Rating DECIMAL(3,2) DEFAULT 0,
    IsActive BIT  DEFAULT 1,
    CONSTRAINT FK_Product_Category
    FOREIGN KEY (CategoryID)
    REFERENCES Categories(CategoryID)
);

-- 4. Orders Table
CREATE TABLE Orders
(
    OrderID INT PRIMARY KEY IDENTITY(1,1),
    CustomerID INT,
    OrderDate DATETIME DEFAULT GETDATE(),
    TotalAmount DECIMAL(12,2),
    Status VARCHAR(30)  DEFAULT 'Pending',
    CONSTRAINT FK_Order_Customer
    FOREIGN KEY (CustomerID)
    REFERENCES Customers(CustomerID)
);

-- 5. OrderItems Table
CREATE TABLE OrderItems
(
    ItemID INT PRIMARY KEY IDENTITY(1,1),
    OrderID INT,
    ProductID INT,
    Quantity INT,
    UnitPrice DECIMAL(10,2),
    CONSTRAINT FK_OrderItems_Order
    FOREIGN KEY (OrderID)
    REFERENCES Orders(OrderID),
    CONSTRAINT FK_OrderItems_Product
    FOREIGN KEY (ProductID)
    REFERENCES Products(ProductID)
);

-- 6. Reviews Table
CREATE TABLE Reviews
(
    ReviewID INT PRIMARY KEY IDENTITY(1,1),
    ProductID INT,
    CustomerID INT,
    Rating INT  CHECK (Rating BETWEEN 1 AND 5),
    ReviewDate DATE  DEFAULT GETDATE(),
    Comment NVARCHAR(500),
    CONSTRAINT FK_Review_Product
    FOREIGN KEY (ProductID)
    REFERENCES Products(ProductID),
    CONSTRAINT FK_Review_Customer
    FOREIGN KEY (CustomerID)
    REFERENCES Customers(CustomerID)
);

-- 7. OrderStaging Table
CREATE TABLE OrderStaging
(
    CustomerID INT,
    ProductID INT,
    Quantity INT,
    UnitPrice DECIMAL(10,2),
    OrderDate DATETIME
);

-- EXTRA CONSTRAINTS (Q15)
ALTER TABLE Products
ADD CONSTRAINT chk_ProductPrice
CHECK (Price > 0 AND Stock >= 0);

ALTER TABLE Reviews
ADD CONSTRAINT uq_CustomerReview
UNIQUE(ProductID, CustomerID);

-- Product Audit Log Table (Q13)
CREATE TABLE ProductAuditLog
(
    LogID INT PRIMARY KEY IDENTITY(1,1),
    Action VARCHAR(50),
    ProductID INT,
    ChangedAt DATETIME DEFAULT GETDATE()
);

------------------------insert rows------------------------
-- CUSTOMERS (15 Rows)
INSERT INTO Customers (FullName, Email, City, JoinDate, Tier)
VALUES
('Raju Kumar','raju@gmail.com','Delhi','2021-01-10','Gold'),
('Priya Sharma','priya@gmail.com','Mumbai','2020-05-18','Platinum'),
('Amit Verma','amit@gmail.com','Delhi','2022-03-15','Silver'),
('Neha Singh','neha@gmail.com','Lucknow','2019-08-11','Gold'),
('Rahul Yadav','rahul@gmail.com','Mumbai','2018-12-22','Platinum'),
('Pooja Mehta','pooja@gmail.com','Noida','2023-02-14','Standard'),
('Ankit Jain','ankit@gmail.com','Delhi','2020-07-01','Silver'),
('Simran Kaur','simran@gmail.com','Mumbai','2021-11-09','Gold'),
('Vikas Gupta','vikas@gmail.com','Pune','2022-01-05','Standard'),
('Karan Malhotra','karan@gmail.com','Delhi','2019-04-19','Platinum'),
('Sneha Kapoor','sneha@gmail.com','Mumbai','2021-09-12','Silver'),
('Arjun Das','arjun@gmail.com','Chennai','2020-06-20','Gold'),
('Meera Patel','meera@gmail.com','Ahmedabad','2018-10-10','Platinum'),
('Rohit Sharma','rohit@gmail.com','Delhi','2022-05-25','Standard'),
('Nisha Verma','nisha@gmail.com','Mumbai','2021-12-31','Gold');

-- CATEGORIES (15 Rows / Recursive hierarchy)
INSERT INTO Categories(Name, ParentID)
VALUES
('Electronics',NULL),      --1
('Mobiles',1),             --2
('Smartphones',2),         --3
('Laptops',1),             --4
('Fashion',NULL),          --5
('Men Clothing',5),        --6
('Women Clothing',5),      --7
('Home',NULL),             --8
('Kitchen',8),             --9
('Furniture',8),           --10
('Books',NULL),            --11
('Education',11),          --12
('Gaming',1),              --13
('Accessories',1),         --14
('Tablets',1);             --15

-- PRODUCTS (15 Rows)
INSERT INTO Products
(Name,CategoryID,Price,Stock,Rating,IsActive)
VALUES
('iPhone 15',3,89999,20,4.8,1),
('Samsung S24',3,74999,15,4.5,1),
('Dell Inspiron',4,65000,10,4.2,1),
('HP Pavilion',4,72000,12,4.4,1),
('Nike T Shirt',6,1500,50,4.1,1),
('Levis Jeans',6,2500,40,4.3,1),
('Saree Premium',7,4500,18,4.6,1),
('Mixer Grinder',9,3500,25,4.0,1),
('Dining Table',10,18000,8,4.4,1),
('Java Programming',12,799,35,4.9,1),
('Gaming Keyboard',13,2999,22,4.3,1),
('Phone Charger',14,999,60,4.2,1),
('iPad Air',15,56000,14,4.7,1),
('Bluetooth Headphones',14,4999,30,4.5,1),
('Old Laptop',4,25000,3,3.2,0);

-- ORDERS (20 Rows)
INSERT INTO Orders
(CustomerID,OrderDate,TotalAmount,Status)
VALUES
(1,'2025-01-10',1998,'Delivered'),
(2,'2025-01-15',89999,'Delivered'),
(3,'2025-02-01',65000,'Pending'),
(4,'2025-02-10',4500,'Delivered'),
(5,'2025-02-15',5998,'Delivered'),
(6,'2025-03-01',799,'Cancelled'),
(7,'2025-03-05',2500,'Delivered'),
(8,'2025-03-12',72000,'Pending'),
(9,'2025-03-20',2999,'Delivered'),
(10,'2025-04-01',56000,'Delivered'),
(11,'2025-04-05',999,'Delivered'),
(12,'2025-04-15',3500,'Pending'),
(13,'2025-05-01',18000,'Delivered'),
(14,'2025-05-07',4999,'Delivered'),
(15,'2025-05-12',74999,'Pending'),
(5,'2025-05-18',2500,'Delivered'),
(5,'2025-05-20',3500,'Delivered'),
(2,'2025-05-25',2999,'Delivered'),
(2,'2025-06-01',1500,'Delivered'),
(1,'2025-06-02',999,'Pending');

-- ORDERITEMS

INSERT INTO OrderItems
(OrderID,ProductID,Quantity,UnitPrice)
VALUES
(1,12,2,999),
(2,1,1,89999),
(3,3,1,65000),
(4,7,1,4500),
(5,11,2,2999),
(6,10,1,799),
(7,6,1,2500),
(8,4,1,72000),
(9,11,1,2999),
(10,13,1,56000),
(11,12,1,999),
(12,8,1,3500),
(13,9,1,18000),
(14,14,1,4999),
(15,2,1,74999),
(16,6,1,2500),
(17,8,1,3500),
(18,11,1,2999),
(19,5,1,1500),
(20,12,1,999);

-- REVIEWS (15 Rows)

INSERT INTO Reviews
(ProductID,CustomerID,Rating,ReviewDate,Comment)
VALUES
(1,2,5,'2025-01-20','Excellent phone'),
(2,5,4,'2025-02-20','Good performance'),
(3,3,4,'2025-02-05','Laptop works well'),
(4,8,5,'2025-03-15','Very fast machine'),
(5,1,4,'2025-04-01','Nice tshirt'),
(6,7,3,'2025-04-03','Average fitting'),
(7,4,5,'2025-04-12','Beautiful saree'),
(8,5,4,'2025-05-01','Useful appliance'),
(9,13,4,'2025-05-05','Strong furniture'),
(10,6,5,'2025-05-10','Excellent book'),
(11,9,4,'2025-05-15','Good keyboard'),
(12,1,3,'2025-05-20','Charger ok'),
(13,10,5,'2025-05-22','Best tablet'),
(14,14,4,'2025-05-25','Sound quality good'),
(1,5,5,'2025-06-01','Amazing iPhone');

-- ORDERSTAGING
INSERT INTO OrderStaging
(CustomerID,ProductID,Quantity,UnitPrice,OrderDate)
VALUES
(1,5,2,1500,'2025-06-10'),
(2,1,1,89999,'2025-06-11'),
(3,3,1,65000,'2025-06-12'),
(4,7,1,4500,'2025-06-13'),
(5,12,3,999,'2025-06-14'),
(6,8,1,3500,'2025-06-15'),
(7,6,2,2500,'2025-06-16'),
(8,4,1,72000,'2025-06-17'),
(9,11,1,2999,'2025-06-18'),
(10,13,1,56000,'2025-06-19'),
(11,14,1,4999,'2025-06-20'),
(12,10,1,799,'2025-06-21'),
(13,9,1,18000,'2025-06-22'),
(14,2,1,74999,'2025-06-23'),
(15,12,2,999,'2025-06-24');



SELECT * FROM Customers;
SELECT * FROM Categories;
SELECT * FROM Products;
SELECT * FROM Orders;
SELECT * FROM OrderItems;
SELECT * FROM Reviews;
SELECT * FROM OrderStaging;