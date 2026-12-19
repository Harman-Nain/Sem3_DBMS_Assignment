DROP DATABASE IF EXISTS courier_db;
CREATE DATABASE courier_db;
USE courier_db;

CREATE TABLE Branch (
 Branch_ID INT AUTO_INCREMENT PRIMARY KEY,
 Branch_Name VARCHAR(60) NOT NULL,
 Address VARCHAR(120),
 City VARCHAR(40) NOT NULL,
 Phone_No VARCHAR(15),
 Manager_Name VARCHAR(60),
 CONSTRAINT uq_branch_name_city UNIQUE (Branch_Name, City)
);
CREATE TABLE Hub (
 Hub_ID INT AUTO_INCREMENT PRIMARY KEY,
 Hub_Name VARCHAR(60) NOT NULL UNIQUE,
 City VARCHAR(40) NOT NULL,
 Capacity INT,
 CONSTRAINT chk_hub_capacity CHECK (Capacity > 0)
);
CREATE TABLE Customer (
 Customer_ID INT AUTO_INCREMENT PRIMARY KEY,
 First_Name VARCHAR(30) NOT NULL,
 Last_Name VARCHAR(30),
 Email VARCHAR(80) UNIQUE,
 Reg_Street VARCHAR(100),
 Reg_City VARCHAR(40),
 Reg_State VARCHAR(40),
 Reg_Pincode CHAR(6),
 Branch_ID INT NOT NULL,
 CONSTRAINT fk_customer_branch FOREIGN KEY (Branch_ID)
 REFERENCES Branch(Branch_ID) ON DELETE RESTRICT ON UPDATE CASCADE
);
CREATE TABLE Customer_Phone (
 Customer_ID INT NOT NULL,
 Phone_No VARCHAR(15) NOT NULL,
 PRIMARY KEY (Customer_ID, Phone_No),
 CONSTRAINT fk_cphone_customer FOREIGN KEY (Customer_ID)
 REFERENCES Customer(Customer_ID) ON DELETE CASCADE ON UPDATE CASCADE,
 CONSTRAINT chk_cphone_nonempty CHECK (CHAR_LENGTH(TRIM(Phone_No)) > 0)
);
CREATE TABLE Recipient (
 Recipient_ID INT AUTO_INCREMENT PRIMARY KEY,
 Name VARCHAR(60) NOT NULL,
 Phone_No VARCHAR(15),
 Del_Street VARCHAR(100) NOT NULL,
 Del_City VARCHAR(40) NOT NULL,
 Del_State VARCHAR(40) NOT NULL,
 Del_Pincode CHAR(6) NOT NULL
);
CREATE TABLE Delivery_Agent (
 Agent_ID INT AUTO_INCREMENT PRIMARY KEY,
 Name VARCHAR(60) NOT NULL,
 Phone_No VARCHAR(15),
 Vehicle_No VARCHAR(15),
 Agent_Type VARCHAR(10) NOT NULL,
 Branch_ID INT NOT NULL,
 CONSTRAINT chk_agent_type CHECK (Agent_Type IN ('Pickup','Delivery','Both')),
 CONSTRAINT fk_agent_branch FOREIGN KEY (Branch_ID)
 REFERENCES Branch(Branch_ID) ON DELETE RESTRICT ON UPDATE CASCADE
);
CREATE TABLE Parcel (
 Tracking_No BIGINT AUTO_INCREMENT PRIMARY KEY,
 Weight DECIMAL(6,2) NOT NULL,
 Length DECIMAL(6,2),
 Breadth DECIMAL(6,2),
 Height DECIMAL(6,2),
 Contents_Description VARCHAR(200),
 Declared_Value DECIMAL(10,2),
 Parcel_Type VARCHAR(10) NOT NULL,
 Booking_Date DATE NOT NULL,
 Customer_ID INT NOT NULL,
 Recipient_ID INT NOT NULL,
 CONSTRAINT chk_parcel_weight CHECK (Weight > 0),
 CONSTRAINT chk_parcel_value CHECK (Declared_Value >= 0),
 CONSTRAINT chk_parcel_type CHECK (Parcel_Type IN ('Document','Package','Fragile')),
 CONSTRAINT fk_parcel_customer FOREIGN KEY (Customer_ID)
 REFERENCES Customer(Customer_ID) ON DELETE RESTRICT ON UPDATE CASCADE,
 CONSTRAINT fk_parcel_recipient FOREIGN KEY (Recipient_ID)
 REFERENCES Recipient(Recipient_ID) ON DELETE RESTRICT ON UPDATE CASCADE
) AUTO_INCREMENT = 700100001;
CREATE TABLE Invoice (
 Invoice_No INT AUTO_INCREMENT PRIMARY KEY,
 Invoice_Date DATE NOT NULL,
 Shipping_Charge DECIMAL(10,2) NOT NULL,
 COD_Amount DECIMAL(10,2) NOT NULL DEFAULT 0,
 Payment_Status VARCHAR(8) NOT NULL DEFAULT 'Pending',
 Tracking_No BIGINT NOT NULL UNIQUE,
 CONSTRAINT chk_inv_ship CHECK (Shipping_Charge >= 0),
 CONSTRAINT chk_inv_cod CHECK (COD_Amount >= 0),
 CONSTRAINT chk_inv_status CHECK (Payment_Status IN ('Paid','Pending')),
 CONSTRAINT fk_invoice_parcel FOREIGN KEY (Tracking_No)
 REFERENCES Parcel(Tracking_No) ON DELETE RESTRICT ON UPDATE CASCADE
);
CREATE TABLE Payment (
 Payment_ID INT AUTO_INCREMENT PRIMARY KEY,
 Payment_Date DATE NOT NULL,
 Amount_Paid DECIMAL(10,2) NOT NULL,
 Payment_Mode VARCHAR(8) NOT NULL,
 Invoice_No INT NOT NULL,
 CONSTRAINT chk_pay_amount CHECK (Amount_Paid > 0),
 CONSTRAINT chk_pay_mode CHECK (Payment_Mode IN ('Cash','UPI','Card','Prepaid')),
 CONSTRAINT fk_payment_invoice FOREIGN KEY (Invoice_No)
 REFERENCES Invoice(Invoice_No) ON DELETE RESTRICT ON UPDATE CASCADE
);
CREATE TABLE Tracking_Event (
 Tracking_No BIGINT NOT NULL,
 Event_No INT NOT NULL,
 Status VARCHAR(20) NOT NULL,
 Event_Timestamp DATETIME NOT NULL,
 Location VARCHAR(60),
 Remarks VARCHAR(200),
 PRIMARY KEY (Tracking_No, Event_No),
 CONSTRAINT chk_event_status CHECK (Status IN ('Booked','Picked Up','At Hub','In Transit',
 'Out for Delivery','Delivered','Failed Delivery')),
 CONSTRAINT fk_event_parcel FOREIGN KEY (Tracking_No)
 REFERENCES Parcel(Tracking_No) ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE TABLE Route_Leg (
 Tracking_No BIGINT NOT NULL,
 Leg_No INT NOT NULL,
 Departure_Time DATETIME NOT NULL,
 Arrival_Time DATETIME,
 Transport_Mode VARCHAR(4) NOT NULL,
 PRIMARY KEY (Tracking_No, Leg_No),
 CONSTRAINT chk_leg_time CHECK (Arrival_Time >= Departure_Time),
 CONSTRAINT chk_leg_mode CHECK (Transport_Mode IN ('Road','Air')),
 CONSTRAINT fk_leg_parcel FOREIGN KEY (Tracking_No)
 REFERENCES Parcel(Tracking_No) ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE TABLE Parcel_Agent (
 Tracking_No BIGINT NOT NULL,
 Role VARCHAR(8) NOT NULL,
 Agent_ID INT NOT NULL,
 Assigned_DateTime DATETIME NOT NULL,
 PRIMARY KEY (Tracking_No, Role),
 CONSTRAINT chk_pa_role CHECK (Role IN ('Pickup','Delivery')),
 CONSTRAINT fk_pa_parcel FOREIGN KEY (Tracking_No)
 REFERENCES Parcel(Tracking_No) ON DELETE CASCADE ON UPDATE CASCADE,
 CONSTRAINT fk_pa_agent FOREIGN KEY (Agent_ID)
 REFERENCES Delivery_Agent(Agent_ID) ON DELETE RESTRICT ON UPDATE CASCADE
);
CREATE TABLE Parcel_Hub (
 Tracking_No BIGINT NOT NULL,
 Hub_ID INT NOT NULL,
 Arrival_Time DATETIME NOT NULL,
 Dispatch_Time DATETIME,
 PRIMARY KEY (Tracking_No, Hub_ID),
 CONSTRAINT chk_ph_time CHECK (Dispatch_Time >= Arrival_Time),
 CONSTRAINT fk_ph_parcel FOREIGN KEY (Tracking_No)
 REFERENCES Parcel(Tracking_No) ON DELETE CASCADE ON UPDATE CASCADE,
 CONSTRAINT fk_ph_hub FOREIGN KEY (Hub_ID)
 REFERENCES Hub(Hub_ID) ON DELETE RESTRICT ON UPDATE CASCADE
);

INSERT INTO Branch (Branch_Name, Address, City, Phone_No, Manager_Name) VALUES
('Connaught Place Branch', '12 Barakhamba Road', 'Delhi', '011-23456789', 'Rajiv Mehra'),
('Andheri Branch', '45 Link Road, Andheri','Mumbai', '022-26781234', 'Sunita Kulkarni'),
('Koramangala Branch', '8 80 Feet Road', 'Bengaluru', '080-41234567', 'Arvind Rao'),
('Salt Lake Branch', 'Sector V, Salt Lake', 'Kolkata', '033-23567890', 'Debashish Sen');
INSERT INTO Hub (Hub_Name, City, Capacity) VALUES
('Delhi North Hub', 'Delhi', 20000),('Mumbai Central Hub', 'Mumbai', 25000),('Bengaluru South Hub', 'Bengaluru', 18000);
INSERT INTO Customer (First_Name, Last_Name, Email, Reg_Street, Reg_City, Reg_State, Reg_Pincode, Branch_ID) VALUES
('Aman', 'Verma', 'aman.verma@example.com', '21 Rajouri Garden', 'Delhi', 'Delhi', '110027', 1),
('Priya', 'Nair', 'priya.nair@example.com', '5 Hill Road, Bandra','Mumbai', 'Maharashtra', '400050', 2),
('Rohit', 'Sharma', NULL, '77 Indiranagar', 'Bengaluru', 'Karnataka', '560038', 3),
('Sneha', 'Das', 'sneha.das@example.com', '9 Park Street', 'Kolkata', 'West Bengal', '700016', 4);
INSERT INTO Customer_Phone (Customer_ID, Phone_No) VALUES
(1,'9810011111'),(1,'9810022222'),(2,'9820033333'),(3,'9845044444'),(3,'9845055555'),(4,'9830066666');
INSERT INTO Recipient (Name, Phone_No, Del_Street, Del_City, Del_State, Del_Pincode) VALUES
('Karan Malhotra', '9811177777', '14 Sector 18', 'Noida', 'Uttar Pradesh', '201301'),
('Neha Joshi', '9820188888', '3 Shivaji Park', 'Mumbai', 'Maharashtra', '400028'),
('Suresh Iyer', '9845199999', '22 JP Nagar', 'Bengaluru', 'Karnataka', '560078'),
('Anita Roy', '9830100000', '6 Ballygunge Place','Kolkata', 'West Bengal', '700019');
INSERT INTO Delivery_Agent (Name, Phone_No, Vehicle_No, Agent_Type, Branch_ID) VALUES
('Manoj Kumar', '9899000001', 'DL01AB1234', 'Both', 1),
('Imran Shaikh', '9892000002', 'MH02CD5678', 'Pickup', 2),
('Ravi Gowda', '9886000003', 'KA03EF9012', 'Delivery', 3),
('Pooja Ghosh', '9831000004', 'WB04GH3456', 'Both', 4);
INSERT INTO Parcel (Weight, Length, Breadth, Height, Contents_Description, Declared_Value, Parcel_Type, Booking_Date, Customer_ID, Recipient_ID) VALUES
(2.50, 30.0, 20.0, 10.0, 'Books', 1500.00, 'Package', '2026-09-01', 1, 1),
(0.40, 25.0, 18.0, 1.0, 'Legal documents', 0.00, 'Document', '2026-09-02', 2, 2),
(5.20, 45.0, 35.0, 25.0, 'Ceramic vase', 4200.00, 'Fragile', '2026-09-03', 3, 3),
(1.10, 28.0, 22.0, 8.0, 'Handloom saree', 3500.00, 'Package', '2026-09-04', 4, 4);
INSERT INTO Invoice (Invoice_Date, Shipping_Charge, COD_Amount, Payment_Status, Tracking_No) VALUES
('2026-09-01', 120.00, 0.00, 'Paid', 700100001),
('2026-09-02', 60.00, 0.00, 'Paid', 700100002),
('2026-09-03', 350.00, 4200.00,'Pending', 700100003),
('2026-09-04', 150.00, 0.00, 'Paid', 700100004);
INSERT INTO Payment (Payment_Date, Amount_Paid, Payment_Mode, Invoice_No) VALUES
('2026-09-01', 120.00, 'UPI', 1),('2026-09-02', 60.00, 'Prepaid', 2),
('2026-09-04', 50.00, 'Cash', 4),('2026-09-05', 100.00, 'Card', 4);
INSERT INTO Tracking_Event (Tracking_No, Event_No, Status, Event_Timestamp, Location, Remarks) VALUES
(700100001,1,'Booked', '2026-09-01 10:00:00','Delhi', 'Booked at counter'),
(700100001,2,'Picked Up', '2026-09-01 14:30:00','Delhi', NULL),
(700100001,3,'At Hub', '2026-09-01 20:15:00','Delhi North Hub', NULL),
(700100001,4,'Out for Delivery','2026-09-02 09:00:00','Noida', NULL),
(700100001,5,'Delivered', '2026-09-02 12:40:00','Noida', 'Signed by recipient'),
(700100002,1,'Booked', '2026-09-02 11:00:00','Mumbai', NULL),
(700100002,2,'Picked Up', '2026-09-02 13:00:00','Mumbai', NULL),
(700100002,3,'Delivered', '2026-09-02 17:30:00','Mumbai', 'Local delivery'),
(700100003,1,'Booked', '2026-09-03 09:30:00','Bengaluru', NULL),
(700100003,2,'Picked Up', '2026-09-03 12:00:00','Bengaluru', 'Handle with care'),
(700100003,3,'At Hub', '2026-09-03 18:00:00','Bengaluru South Hub',NULL),
(700100003,4,'In Transit', '2026-09-04 06:00:00','Bengaluru', NULL),
(700100004,1,'Booked', '2026-09-04 15:00:00','Kolkata', NULL);
INSERT INTO Route_Leg (Tracking_No, Leg_No, Departure_Time, Arrival_Time, Transport_Mode) VALUES
(700100001,1,'2026-09-01 15:00:00','2026-09-01 20:00:00','Road'),
(700100001,2,'2026-09-02 06:00:00','2026-09-02 08:30:00','Road'),
(700100002,1,'2026-09-02 13:30:00','2026-09-02 17:00:00','Road'),
(700100003,1,'2026-09-03 13:00:00','2026-09-03 17:45:00','Road'),
(700100003,2,'2026-09-04 06:30:00', NULL, 'Road');
INSERT INTO Parcel_Agent (Tracking_No, Role, Agent_ID, Assigned_DateTime) VALUES
(700100001,'Pickup', 1,'2026-09-01 10:15:00'),(700100001,'Delivery', 1,'2026-09-01 20:30:00'),
(700100002,'Pickup', 2,'2026-09-02 11:10:00'),(700100002,'Delivery', 2,'2026-09-02 13:10:00'),
(700100003,'Pickup', 3,'2026-09-03 09:45:00'),(700100004,'Pickup', 4,'2026-09-04 15:10:00');
INSERT INTO Parcel_Hub (Tracking_No, Hub_ID, Arrival_Time, Dispatch_Time) VALUES
(700100001,1,'2026-09-01 20:00:00','2026-09-02 05:30:00'),(700100003,3,'2026-09-03 17:45:00', NULL);