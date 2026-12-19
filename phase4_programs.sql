-- =====================================================================
-- DBMS Project Phase 4 : Applied Stored Programs (MySQL 8.0)
-- Courier and Parcel Delivery Service | Harman Nain | 2510992747 | G-11
-- Run AFTER the Phase 3 tables and sample data exist in courier_db.
-- Creation order: functions -> triggers -> procedures -> cursor programs
-- =====================================================================
USE courier_db;

DELIMITER $$

-- ---------------------------------------------------------------------
-- FUNCTION 1 : fn_invoice_balance
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_invoice_balance$$
CREATE FUNCTION fn_invoice_balance(p_invoice_no INT)
RETURNS DECIMAL(10,2)
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_paid  DECIMAL(10,2) DEFAULT 0;

    -- Invoice not found: SELECT ... INTO finds no row, v_total stays NULL
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_total = NULL;
    -- Any other error: return NULL instead of failing the calling query
    DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN NULL;

    SELECT Shipping_Charge + COD_Amount INTO v_total
    FROM Invoice WHERE Invoice_No = p_invoice_no;

    IF v_total IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT COALESCE(SUM(Amount_Paid), 0) INTO v_paid
    FROM Payment WHERE Invoice_No = p_invoice_no;

    RETURN v_total - v_paid;
END$$

-- ---------------------------------------------------------------------
-- FUNCTION 2 : fn_calc_shipping
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_calc_shipping$$
CREATE FUNCTION fn_calc_shipping(p_weight DECIMAL(6,2), p_type VARCHAR(10))
RETURNS DECIMAL(10,2)
DETERMINISTIC
BEGIN
    DECLARE v_charge DECIMAL(10,2);

    IF p_weight IS NULL OR p_weight <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Weight must be greater than zero';
    END IF;

    CASE p_type
        WHEN 'Document' THEN SET v_charge = 40 + 25 * p_weight;
        WHEN 'Package'  THEN SET v_charge = 50 + 25 * p_weight;
        WHEN 'Fragile'  THEN SET v_charge = (50 + 25 * p_weight) * 1.5;
        ELSE
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Invalid parcel type: use Document, Package or Fragile';
    END CASE;

    RETURN ROUND(v_charge, 2);
END$$

-- ---------------------------------------------------------------------
-- TRIGGER 1 : trg_payment_before_insert  (Rule 14)
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_payment_before_insert$$
CREATE TRIGGER trg_payment_before_insert
BEFORE INSERT ON Payment
FOR EACH ROW
BEGIN
    DECLARE v_balance DECIMAL(10,2);
    DECLARE v_text    VARCHAR(200);

    SET v_balance = fn_invoice_balance(NEW.Invoice_No);

    IF v_balance IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment rejected: invoice does not exist';
    ELSEIF NEW.Amount_Paid > v_balance THEN
        SET v_text = CONCAT('Payment rejected: amount ', NEW.Amount_Paid,
                            ' exceeds outstanding balance ', v_balance);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_text;
    END IF;
END$$

-- ---------------------------------------------------------------------
-- TRIGGER 2 : trg_event_before_insert  (Rules 10 and 15)
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_event_before_insert$$
CREATE TRIGGER trg_event_before_insert
BEFORE INSERT ON Tracking_Event
FOR EACH ROW
BEGIN
    DECLARE v_last_time   DATETIME;
    DECLARE v_last_status VARCHAR(20);
    DECLARE v_invoice_no  INT;
    DECLARE v_cod         DECIMAL(10,2);

    SELECT MAX(Event_Timestamp) INTO v_last_time
    FROM Tracking_Event WHERE Tracking_No = NEW.Tracking_No;

    IF v_last_time IS NULL THEN
        -- first event of a parcel must be 'Booked' (Rule 10)
        IF NEW.Status <> 'Booked' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Tracking event rejected: the first event of a parcel must be Booked';
        END IF;
    ELSE
        IF NEW.Event_Timestamp < v_last_time THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Tracking event rejected: timestamp is earlier than the previous event';
        END IF;

        SELECT Status INTO v_last_status
        FROM Tracking_Event WHERE Tracking_No = NEW.Tracking_No
        ORDER BY Event_No DESC LIMIT 1;

        IF v_last_status = 'Delivered' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Tracking event rejected: parcel is already Delivered';
        END IF;
    END IF;

    -- 'Delivered' for a COD parcel only after the invoice is fully paid (Rule 15)
    IF NEW.Status = 'Delivered' THEN
        SELECT Invoice_No, COD_Amount INTO v_invoice_no, v_cod
        FROM Invoice WHERE Tracking_No = NEW.Tracking_No;

        IF v_cod > 0 AND fn_invoice_balance(v_invoice_no) > 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Delivery rejected: COD amount not yet collected (invoice has an unpaid balance)';
        END IF;
    END IF;
END$$

-- ---------------------------------------------------------------------
-- PROCEDURE 1 : sp_book_parcel
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_book_parcel$$
CREATE PROCEDURE sp_book_parcel(
    IN  p_customer_id  INT,
    IN  p_recipient_id INT,
    IN  p_weight       DECIMAL(6,2),
    IN  p_length       DECIMAL(6,2),
    IN  p_breadth      DECIMAL(6,2),
    IN  p_height       DECIMAL(6,2),
    IN  p_contents     VARCHAR(200),
    IN  p_declared     DECIMAL(10,2),
    IN  p_type         VARCHAR(10),
    IN  p_cod          DECIMAL(10,2),
    IN  p_pickup_agent INT,
    OUT p_tracking_no  BIGINT,
    OUT p_invoice_no   INT,
    OUT p_message      VARCHAR(200)
)
BEGIN
    DECLARE v_agent_type VARCHAR(10);
    DECLARE v_charge     DECIMAL(10,2);
    DECLARE v_msg        TEXT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        ROLLBACK;
        SET p_tracking_no = NULL;
        SET p_invoice_no  = NULL;
        SET p_message     = CONCAT('Booking failed: ', LEFT(v_msg, 170));
    END;

    SET p_tracking_no = NULL;
    SET p_invoice_no  = NULL;

    START TRANSACTION;

    -- the pickup agent must exist and be allowed to pick up (Rule 9)
    SELECT Agent_Type INTO v_agent_type
    FROM Delivery_Agent WHERE Agent_ID = p_pickup_agent;

    IF v_agent_type IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pickup agent does not exist';
    ELSEIF v_agent_type = 'Delivery' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Agent is a Delivery-only agent and cannot be assigned for pickup';
    END IF;

    SET v_charge = fn_calc_shipping(p_weight, p_type);

    INSERT INTO Parcel (Weight, Length, Breadth, Height, Contents_Description,
                        Declared_Value, Parcel_Type, Booking_Date, Customer_ID, Recipient_ID)
    VALUES (p_weight, p_length, p_breadth, p_height, p_contents,
            p_declared, p_type, CURDATE(), p_customer_id, p_recipient_id);
    SET p_tracking_no = LAST_INSERT_ID();

    INSERT INTO Invoice (Invoice_Date, Shipping_Charge, COD_Amount, Payment_Status, Tracking_No)
    VALUES (CURDATE(), v_charge, IFNULL(p_cod, 0), 'Pending', p_tracking_no);
    SET p_invoice_no = LAST_INSERT_ID();

    INSERT INTO Tracking_Event (Tracking_No, Event_No, Status, Event_Timestamp, Location, Remarks)
    SELECT p_tracking_no, 1, 'Booked', NOW(), b.City, 'Booked through sp_book_parcel'
    FROM Customer c JOIN Branch b ON b.Branch_ID = c.Branch_ID
    WHERE c.Customer_ID = p_customer_id;

    INSERT INTO Parcel_Agent (Tracking_No, Role, Agent_ID, Assigned_DateTime)
    VALUES (p_tracking_no, 'Pickup', p_pickup_agent, NOW());

    COMMIT;
    SET p_message = CONCAT('Parcel booked: Tracking_No ', p_tracking_no,
                           ', Invoice_No ', p_invoice_no,
                           ', Shipping_Charge ', v_charge);
END$$

-- ---------------------------------------------------------------------
-- PROCEDURE 2 : sp_record_payment
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_record_payment$$
CREATE PROCEDURE sp_record_payment(
    IN  p_invoice_no INT,
    IN  p_amount     DECIMAL(10,2),
    IN  p_mode       VARCHAR(8),
    OUT p_status     VARCHAR(8),
    OUT p_balance    DECIMAL(10,2),
    OUT p_message    VARCHAR(200)
)
BEGIN
    DECLARE v_msg TEXT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        ROLLBACK;
        SET p_message = CONCAT('Payment failed: ', LEFT(v_msg, 170));
        SET p_status  = (SELECT Payment_Status FROM Invoice WHERE Invoice_No = p_invoice_no);
        SET p_balance = fn_invoice_balance(p_invoice_no);
    END;

    START TRANSACTION;

    IF fn_invoice_balance(p_invoice_no) IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice does not exist';
    END IF;

    INSERT INTO Payment (Payment_Date, Amount_Paid, Payment_Mode, Invoice_No)
    VALUES (CURDATE(), p_amount, p_mode, p_invoice_no);

    SET p_balance = fn_invoice_balance(p_invoice_no);

    IF p_balance = 0 THEN
        UPDATE Invoice SET Payment_Status = 'Paid' WHERE Invoice_No = p_invoice_no;
    END IF;

    SELECT Payment_Status INTO p_status FROM Invoice WHERE Invoice_No = p_invoice_no;

    COMMIT;
    SET p_message = CONCAT('Payment of ', p_amount, ' recorded for invoice ', p_invoice_no);
END$$

-- ---------------------------------------------------------------------
-- CURSOR PROGRAM 1 : sp_reconcile_invoice_status
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_reconcile_invoice_status$$
CREATE PROCEDURE sp_reconcile_invoice_status(OUT p_corrected INT)
BEGIN
    DECLARE done      INT DEFAULT 0;
    DECLARE v_invoice INT;
    DECLARE v_old     VARCHAR(8);
    DECLARE v_new     VARCHAR(8);
    DECLARE v_balance DECIMAL(10,2);
    DECLARE v_msg     TEXT;

    DECLARE cur_invoice CURSOR FOR
        SELECT Invoice_No, Payment_Status FROM Invoice ORDER BY Invoice_No;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        ROLLBACK;
        SET p_corrected = -1;
        SELECT CONCAT('Reconciliation failed: ', v_msg) AS error_message;
    END;

    SET p_corrected = 0;
    DROP TEMPORARY TABLE IF EXISTS tmp_recon_log;
    CREATE TEMPORARY TABLE tmp_recon_log (
        Invoice_No INT, Old_Status VARCHAR(8), New_Status VARCHAR(8), Balance DECIMAL(10,2));

    START TRANSACTION;
    OPEN cur_invoice;
    read_loop: LOOP
        FETCH cur_invoice INTO v_invoice, v_old;
        IF done = 1 THEN
            LEAVE read_loop;
        END IF;

        SET v_balance = fn_invoice_balance(v_invoice);
        SET v_new = IF(v_balance <= 0, 'Paid', 'Pending');

        IF v_new <> v_old THEN
            UPDATE Invoice SET Payment_Status = v_new WHERE Invoice_No = v_invoice;
            INSERT INTO tmp_recon_log VALUES (v_invoice, v_old, v_new, v_balance);
            SET p_corrected = p_corrected + 1;
        END IF;
    END LOOP;
    CLOSE cur_invoice;
    COMMIT;

    SELECT * FROM tmp_recon_log;
END$$

-- ---------------------------------------------------------------------
-- CURSOR PROGRAM 2 : sp_agent_workload_report
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_agent_workload_report$$
CREATE PROCEDURE sp_agent_workload_report(IN p_max_load INT)
BEGIN
    DECLARE done      INT DEFAULT 0;
    DECLARE v_agent   INT;
    DECLARE v_name    VARCHAR(60);
    DECLARE v_city    VARCHAR(40);
    DECLARE v_total   INT;
    DECLARE v_pending INT;
    DECLARE v_level   VARCHAR(12);
    DECLARE v_msg     TEXT;

    DECLARE cur_agent CURSOR FOR
        SELECT a.Agent_ID, a.Name, b.City
        FROM Delivery_Agent a JOIN Branch b ON b.Branch_ID = a.Branch_ID
        ORDER BY a.Agent_ID;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        SELECT CONCAT('Report failed: ', v_msg) AS error_message;
    END;

    IF p_max_load IS NULL OR p_max_load < 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'p_max_load must be at least 1';
    END IF;

    DROP TEMPORARY TABLE IF EXISTS tmp_agent_workload;
    CREATE TEMPORARY TABLE tmp_agent_workload (
        Agent_ID INT, Agent_Name VARCHAR(60), Branch_City VARCHAR(40),
        Parcels_Assigned INT, Parcels_Pending INT, Load_Status VARCHAR(12));

    OPEN cur_agent;
    agent_loop: LOOP
        FETCH cur_agent INTO v_agent, v_name, v_city;
        IF done = 1 THEN
            LEAVE agent_loop;
        END IF;

        SELECT COUNT(DISTINCT Tracking_No) INTO v_total
        FROM Parcel_Agent WHERE Agent_ID = v_agent;

        SELECT COUNT(DISTINCT pa.Tracking_No) INTO v_pending
        FROM Parcel_Agent pa
        WHERE pa.Agent_ID = v_agent
          AND NOT EXISTS (SELECT 1 FROM Tracking_Event e
                          WHERE e.Tracking_No = pa.Tracking_No AND e.Status = 'Delivered');

        IF v_pending = 0 THEN
            SET v_level = 'Available';
        ELSEIF v_pending < p_max_load THEN
            SET v_level = 'Normal';
        ELSE
            SET v_level = 'Overloaded';
        END IF;

        INSERT INTO tmp_agent_workload
        VALUES (v_agent, v_name, v_city, v_total, v_pending, v_level);
    END LOOP;
    CLOSE cur_agent;

    SELECT * FROM tmp_agent_workload ORDER BY Parcels_Pending DESC, Agent_ID;
END$$

DELIMITER ;