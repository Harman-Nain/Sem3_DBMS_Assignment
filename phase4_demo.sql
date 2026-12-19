-- Phase 4 demo script: run on a fresh courier_db (phase3_setup.sql + phase4_programs.sql), in this order.
-- 'SET timestamp' fixes NOW() to the report date so the output matches the screenshots (optional).
USE courier_db;

-- ---- d00_objects ----
SELECT ROUTINE_TYPE, ROUTINE_NAME FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = 'courier_db' ORDER BY ROUTINE_TYPE, ROUTINE_NAME;
SELECT TRIGGER_NAME, ACTION_TIMING, EVENT_MANIPULATION, EVENT_OBJECT_TABLE FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = 'courier_db';

-- ---- d01_fn_shipping ----
SELECT fn_calc_shipping(2.50,'Package') AS Package_2_5kg, fn_calc_shipping(0.40,'Document') AS Document_0_4kg, fn_calc_shipping(5.20,'Fragile') AS Fragile_5_2kg;
SELECT fn_calc_shipping(-1,'Package') AS bad_weight;
SELECT fn_calc_shipping(1.0,'Parcel') AS bad_type;

-- ---- d02_fn_balance ----
SELECT Invoice_No, (Shipping_Charge + COD_Amount) AS Total_Amount, fn_invoice_balance(Invoice_No) AS Balance, Payment_Status FROM Invoice;
SELECT fn_invoice_balance(999) AS missing_invoice;

-- ---- d03_trg_payment ----
INSERT INTO Payment (Payment_Date, Amount_Paid, Payment_Mode, Invoice_No) VALUES ('2026-12-09', 5000.00, 'Cash', 3);
INSERT INTO Payment (Payment_Date, Amount_Paid, Payment_Mode, Invoice_No) VALUES ('2026-12-09', 10.00, 'Cash', 4);
INSERT INTO Payment (Payment_Date, Amount_Paid, Payment_Mode, Invoice_No) VALUES ('2026-12-09', 10.00, 'Cash', 999);
INSERT INTO Payment (Payment_Date, Amount_Paid, Payment_Mode, Invoice_No) VALUES ('2026-12-09', 500.00, 'UPI', 3);
SELECT Payment_ID, Invoice_No, Amount_Paid, Payment_Mode FROM Payment ORDER BY Payment_ID;
SELECT fn_invoice_balance(3) AS Balance_Invoice_3;

-- ---- d04_trg_event ----
INSERT INTO Tracking_Event (Tracking_No, Event_No, Status, Event_Timestamp, Location) VALUES (700100003, 5, 'Out for Delivery', '2026-09-01 08:00:00', 'Bengaluru');
INSERT INTO Tracking_Event (Tracking_No, Event_No, Status, Event_Timestamp, Location, Remarks) VALUES (700100003, 5, 'Delivered', '2026-09-05 11:00:00', 'Bengaluru', 'COD collected');
INSERT INTO Tracking_Event (Tracking_No, Event_No, Status, Event_Timestamp, Location) VALUES (700100003, 5, 'Out for Delivery', '2026-09-05 08:00:00', 'Bengaluru');
INSERT INTO Tracking_Event (Tracking_No, Event_No, Status, Event_Timestamp, Location) VALUES (700100002, 4, 'In Transit', '2026-09-03 10:00:00', 'Mumbai');
SELECT Event_No, Status, Event_Timestamp, Location FROM Tracking_Event WHERE Tracking_No = 700100003 ORDER BY Event_No;

-- ---- d05_proc_book ----
SET timestamp = UNIX_TIMESTAMP('2026-12-09 10:30:00');
CALL sp_book_parcel(1, 2, 1.20, 20, 15, 10, 'Gift box', 800.00, 'Package', 0, 1, @tn, @inv, @msg);
SELECT @tn AS Tracking_No, @inv AS Invoice_No, @msg AS Message;
SELECT p.Tracking_No, p.Weight, p.Parcel_Type, p.Booking_Date, i.Invoice_No, i.Shipping_Charge, i.COD_Amount, i.Payment_Status FROM Parcel p JOIN Invoice i ON i.Tracking_No = p.Tracking_No WHERE p.Tracking_No = @tn;
SELECT e.Event_No, e.Status, e.Event_Timestamp, e.Location, pa.Role, pa.Agent_ID FROM Tracking_Event e JOIN Parcel_Agent pa ON pa.Tracking_No = e.Tracking_No WHERE e.Tracking_No = @tn;
CALL sp_book_parcel(1, 2, 1.20, 20, 15, 10, 'Gift box', 800.00, 'Package', 0, 3, @t2, @i2, @m2);
SELECT @t2 AS Tracking_No, @i2 AS Invoice_No, @m2 AS Message;
CALL sp_book_parcel(1, 2, -1, 20, 15, 10, 'Gift box', 800.00, 'Package', 0, 1, @t3, @i3, @m3);
SELECT @t3 AS Tracking_No, @i3 AS Invoice_No, @m3 AS Message;
CALL sp_book_parcel(99, 2, 1.20, 20, 15, 10, 'Gift box', 800.00, 'Package', 0, 1, @t4, @i4, @m4);
SELECT @t4 AS Tracking_No, @i4 AS Invoice_No, LEFT(@m4, 75) AS Message;
SELECT COUNT(*) AS Parcels_After_Failures FROM Parcel;

-- ---- d06_proc_pay ----
SET timestamp = UNIX_TIMESTAMP('2026-12-09 11:00:00');
CALL sp_record_payment(3, 1000.00, 'Card', @st, @bal, @msg);
SELECT @st AS Status, @bal AS Balance, @msg AS Message;
CALL sp_record_payment(3, 9999.00, 'Cash', @st, @bal, @msg);
SELECT @st AS Status, @bal AS Balance, @msg AS Message;
CALL sp_record_payment(999, 10.00, 'Cash', @st, @bal, @msg);
SELECT @st AS Status, @bal AS Balance, @msg AS Message;
CALL sp_record_payment(3, 3050.00, 'Cash', @st, @bal, @msg);
SELECT @st AS Status, @bal AS Balance, @msg AS Message;
SELECT Payment_ID, Invoice_No, Amount_Paid, Payment_Mode FROM Payment WHERE Invoice_No = 3;

-- ---- d07_trg_event_ok ----
INSERT INTO Tracking_Event (Tracking_No, Event_No, Status, Event_Timestamp, Location, Remarks) VALUES (700100003, 6, 'Delivered', '2026-09-05 11:00:00', 'Bengaluru', 'COD collected');
SELECT Event_No, Status, Event_Timestamp, Location, Remarks FROM Tracking_Event WHERE Tracking_No = 700100003 ORDER BY Event_No;

-- ---- d08_cursor_workload ----
CALL sp_agent_workload_report(2);
CALL sp_agent_workload_report(1);
CALL sp_agent_workload_report(0);

-- ---- d09_cursor_reconcile ----
UPDATE Invoice SET Payment_Status = 'Pending' WHERE Invoice_No IN (1, 2);
INSERT INTO Payment (Payment_Date, Amount_Paid, Payment_Mode, Invoice_No) VALUES ('2026-12-09', 80.00, 'UPI', 5);
SELECT Invoice_No, (Shipping_Charge + COD_Amount) AS Total_Amount, fn_invoice_balance(Invoice_No) AS Balance, Payment_Status FROM Invoice;
CALL sp_reconcile_invoice_status(@fixed);
SELECT @fixed AS Invoices_Corrected;
SELECT Invoice_No, (Shipping_Charge + COD_Amount) AS Total_Amount, fn_invoice_balance(Invoice_No) AS Balance, Payment_Status FROM Invoice;