CREATE DATABASE IF NOT EXISTS ev_charging;
USE ev_charging;

DROP TABLE IF EXISTS charging_logs;
DROP TABLE IF EXISTS bookings;
DROP TABLE IF EXISTS charging_stations;
DROP TABLE IF EXISTS users;
DROP TABLE IF EXISTS audit_log;

-- TABLE WITH MULTIPLE CONSTRAINTS: PRIMARY KEY, UNIQUE, NOT NULL, CHECK
CREATE TABLE users (
  id INT PRIMARY KEY AUTO_INCREMENT,
  name VARCHAR(100) NOT NULL,
  email VARCHAR(150) NOT NULL UNIQUE,
  password VARCHAR(255) NOT NULL,
  phone VARCHAR(15),
  role ENUM('admin', 'user') NOT NULL DEFAULT 'user',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT ck_email_format CHECK (email LIKE '%@%.%'),
  CONSTRAINT ck_password_length CHECK (LENGTH(password) >= 6)
);

-- TABLE WITH CHECK CONSTRAINT AND UNIQUE COMPOSITE KEY
CREATE TABLE charging_stations (
  id INT PRIMARY KEY AUTO_INCREMENT,
  station_name VARCHAR(120) NOT NULL,
  location VARCHAR(255) NOT NULL UNIQUE,
  total_slots INT NOT NULL CHECK (total_slots > 0),
  available_slots INT NOT NULL DEFAULT 0 CHECK (available_slots >= 0 AND available_slots <= total_slots),
  cost_per_kwh DECIMAL(5, 2) NOT NULL CHECK (cost_per_kwh > 0),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uc_station_location UNIQUE (station_name, location)
);

-- TABLE WITH FOREIGN KEY CONSTRAINTS AND CHECK CONSTRAINTS
CREATE TABLE bookings (
  id INT PRIMARY KEY AUTO_INCREMENT,
  user_id INT NOT NULL,
  station_id INT NOT NULL,
  booking_date DATE NOT NULL,
  start_time TIME NOT NULL,
  end_time TIME NOT NULL,
  status ENUM('booked', 'completed', 'cancelled') NOT NULL DEFAULT 'booked',
  total_cost DECIMAL(10, 2),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_bookings_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_bookings_station FOREIGN KEY (station_id) REFERENCES charging_stations(id) ON DELETE CASCADE,
  CONSTRAINT ck_time_order CHECK (start_time < end_time),
  CONSTRAINT ck_booking_date CHECK (booking_date >= CURDATE())
);

-- TABLE WITH FOREIGN KEY AND CHECK CONSTRAINTS
CREATE TABLE charging_logs (
  id INT PRIMARY KEY AUTO_INCREMENT,
  booking_id INT NOT NULL,
  energy_used_kwh FLOAT NOT NULL CHECK (energy_used_kwh > 0),
  charging_start DATETIME NOT NULL,
  charging_end DATETIME NOT NULL,
  duration_minutes INT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_logs_booking FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
  CONSTRAINT ck_energy_used CHECK (energy_used_kwh <= 500),
  CONSTRAINT ck_charging_time CHECK (charging_end > charging_start)
);

-- AUDIT LOG TABLE FOR TRIGGERS
CREATE TABLE audit_log (
  id INT PRIMARY KEY AUTO_INCREMENT,
  action VARCHAR(50),
  table_name VARCHAR(50),
  record_id INT,
  old_value VARCHAR(255),
  new_value VARCHAR(255),
  changed_by INT,
  changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============ INSERT SAMPLE DATA ============
INSERT INTO users (name, email, password, role, phone)
VALUES
  ('Admin', 'admin@ev.com', 'admin123', 'admin', '1234567890'),
  ('John Doe', 'john@example.com', 'password123', 'user', '9876543210'),
  ('Jane Smith', 'jane@example.com', 'secure456', 'user', '5551234567'),
  ('Mike Johnson', 'mike@example.com', 'pass789', 'user', '5559876543');

INSERT INTO charging_stations (station_name, location, total_slots, available_slots, cost_per_kwh)
VALUES
  ('Station A', 'Downtown', 5, 5, 12.50),
  ('Station B', 'Airport Road', 8, 8, 15.00),
  ('Station C', 'Mall Central', 3, 3, 11.75),
  ('Station D', 'Highway North', 6, 6, 13.25);

INSERT INTO bookings (user_id, station_id, booking_date, start_time, end_time, status, total_cost)
VALUES
  (2, 1, '2026-03-20', '09:00', '12:00', 'completed', 45.00),
  (3, 2, '2026-03-20', '10:30', '13:30', 'completed', 67.50),
  (2, 3, '2026-03-21', '14:00', '16:00', 'booked', 35.25),
  (4, 1, '2026-03-21', '08:00', '10:00', 'booked', 37.50),
  (3, 4, '2026-03-22', '11:00', '14:00', 'completed', 59.25);

INSERT INTO charging_logs (booking_id, energy_used_kwh, charging_start, charging_end, duration_minutes)
VALUES
  (1, 3.6, '2026-03-20 09:00:00', '2026-03-20 12:00:00', 180),
  (2, 4.5, '2026-03-20 10:30:00', '2026-03-20 13:30:00', 180),
  (5, 4.25, '2026-03-22 11:00:00', '2026-03-22 14:00:00', 180);

-- ============ VIEWS (COMPLEX QUERIES WITH JOINS AND AGGREGATE FUNCTIONS) ============

-- VIEW 1: User booking summary with aggregate functions (COUNT, SUM, AVG)
CREATE VIEW user_booking_summary AS
SELECT 
    u.id,
    u.name,
    u.email,
    COUNT(b.id) AS total_bookings,
    SUM(CASE WHEN b.status = 'completed' THEN 1 ELSE 0 END) AS completed_bookings,
    SUM(CASE WHEN b.status = 'booked' THEN 1 ELSE 0 END) AS active_bookings,
    SUM(CASE WHEN b.status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled_bookings,
    COALESCE(SUM(b.total_cost), 0) AS total_spent,
    COALESCE(AVG(b.total_cost), 0) AS avg_booking_cost,
    COALESCE(SUM(cl.energy_used_kwh), 0) AS total_energy_used
FROM users u
LEFT JOIN bookings b ON u.id = b.user_id
LEFT JOIN charging_logs cl ON b.id = cl.booking_id
GROUP BY u.id, u.name, u.email;

-- VIEW 2: Station performance with aggregate functions (COUNT, SUM, AVG, MAX, MIN)
CREATE VIEW station_performance AS
SELECT 
    cs.id,
    cs.station_name,
    cs.location,
    cs.total_slots,
    COUNT(DISTINCT b.id) AS total_bookings,
    SUM(CASE WHEN b.status = 'completed' THEN 1 ELSE 0 END) AS completed_sessions,
    COALESCE(AVG(cl.energy_used_kwh), 0) AS avg_energy_per_session,
    COALESCE(MAX(cl.energy_used_kwh), 0) AS max_energy_used,
    COALESCE(MIN(cl.energy_used_kwh), 0) AS min_energy_used,
    COALESCE(SUM(cl.energy_used_kwh), 0) AS total_energy_dispensed,
    COALESCE(ROUND(SUM(cl.energy_used_kwh) * cs.cost_per_kwh, 2), 0) AS total_revenue
FROM charging_stations cs
LEFT JOIN bookings b ON cs.id = b.station_id
LEFT JOIN charging_logs cl ON b.id = cl.booking_id
GROUP BY cs.id, cs.station_name, cs.location, cs.total_slots, cs.cost_per_kwh;

-- VIEW 3: Monthly charging statistics (complex grouping and aggregate functions)
CREATE VIEW monthly_charging_stats AS
SELECT 
    YEAR(b.booking_date) AS year,
    MONTH(b.booking_date) AS month,
    COUNT(DISTINCT b.id) AS total_bookings,
    COUNT(DISTINCT b.user_id) AS unique_users,
    COALESCE(SUM(cl.energy_used_kwh), 0) AS total_energy_kwh,
    COALESCE(AVG(cl.energy_used_kwh), 0) AS avg_energy_per_booking,
    COALESCE(SUM(b.total_cost), 0) AS total_revenue,
    COALESCE(AVG(b.total_cost), 0) AS avg_booking_cost
FROM bookings b
LEFT JOIN charging_logs cl ON b.id = cl.booking_id
WHERE b.status = 'completed'
GROUP BY YEAR(b.booking_date), MONTH(b.booking_date);

-- ============ STORED FUNCTIONS ============

-- FUNCTION 1: Calculate charging cost based on energy and station rate
DELIMITER //
CREATE FUNCTION calculate_charging_cost(
    p_energy_kwh FLOAT,
    p_station_id INT
) RETURNS DECIMAL(10, 2) DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE v_cost_per_kwh DECIMAL(5, 2);
    DECLARE v_total_cost DECIMAL(10, 2);
    
    SELECT cost_per_kwh INTO v_cost_per_kwh 
    FROM charging_stations 
    WHERE id = p_station_id;
    
    SET v_total_cost = p_energy_kwh * v_cost_per_kwh;
    RETURN v_total_cost;
END //
DELIMITER ;

-- FUNCTION 2: Calculate booking duration in hours
DELIMITER //
CREATE FUNCTION calculate_duration_hours(
    p_start_time TIME,
    p_end_time TIME
) RETURNS DECIMAL(5, 2) DETERMINISTIC
BEGIN
    RETURN ROUND((TIME_TO_SEC(p_end_time) - TIME_TO_SEC(p_start_time)) / 3600, 2);
END //
DELIMITER ;

-- FUNCTION 3: Get user's total energy consumption (aggregate function usage in function)
DELIMITER //
CREATE FUNCTION get_user_total_energy(
    p_user_id INT
) RETURNS FLOAT READS SQL DATA
BEGIN
    DECLARE v_total_energy FLOAT;
    
    SELECT COALESCE(SUM(cl.energy_used_kwh), 0) INTO v_total_energy
    FROM charging_logs cl
    INNER JOIN bookings b ON cl.booking_id = b.id
    WHERE b.user_id = p_user_id;
    
    RETURN v_total_energy;
END //
DELIMITER ;

-- FUNCTION 4: Get available slots at station
DELIMITER //
CREATE FUNCTION get_available_slots(
    p_station_id INT
) RETURNS INT READS SQL DATA
BEGIN
    DECLARE v_available INT;
    
    SELECT available_slots INTO v_available
    FROM charging_stations
    WHERE id = p_station_id;
    
    RETURN COALESCE(v_available, 0);
END //
DELIMITER ;

-- ============ STORED PROCEDURES WITH EXCEPTION HANDLING ============

-- PROCEDURE 1: Add a new booking with proper exception handling
DELIMITER //
CREATE PROCEDURE add_new_booking(
    IN p_user_id INT,
    IN p_station_id INT,
    IN p_booking_date DATE,
    IN p_start_time TIME,
    IN p_end_time TIME,
    OUT p_booking_id INT,
    OUT p_status VARCHAR(100)
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET p_status = 'ERROR: Booking failed due to invalid data or constraint violation';
        SET p_booking_id = -1;
    END;
    
    DECLARE EXIT HANDLER FOR NOT FOUND
    BEGIN
        SET p_status = 'ERROR: User or station not found';
        SET p_booking_id = -1;
    END;
    
    -- Validate inputs
    IF p_start_time >= p_end_time THEN
        SET p_status = 'ERROR: Start time must be before end time';
        SET p_booking_id = -1;
    ELSEIF p_booking_date < CURDATE() THEN
        SET p_status = 'ERROR: Booking date cannot be in the past';
        SET p_booking_id = -1;
    ELSE
        -- Check if user exists
        SELECT id INTO p_user_id FROM users WHERE id = p_user_id;
        
        -- Check if station has available slots
        IF get_available_slots(p_station_id) <= 0 THEN
            SET p_status = 'ERROR: No available slots at this station';
            SET p_booking_id = -1;
        ELSE
            -- Calculate cost and insert booking
            INSERT INTO bookings (user_id, station_id, booking_date, start_time, end_time, status, total_cost)
            VALUES (p_user_id, p_station_id, p_booking_date, p_start_time, p_end_time, 'booked', 
                    calculate_charging_cost(0, p_station_id));
            
            SET p_booking_id = LAST_INSERT_ID();
            SET p_status = 'SUCCESS: Booking created with ID ' || p_booking_id;
        END IF;
    END IF;
END //
DELIMITER ;

-- PROCEDURE 2: Complete a booking with cursor to process charging logs
DELIMITER //
CREATE PROCEDURE complete_booking_with_logs(
    IN p_booking_id INT,
    IN p_energy_kwh FLOAT,
    OUT p_result VARCHAR(200)
)
BEGIN
    DECLARE v_user_id INT;
    DECLARE v_station_id INT;
    DECLARE v_total_cost DECIMAL(10, 2);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET p_result = 'ERROR: Failed to complete booking';
        ROLLBACK;
    END;
    
    START TRANSACTION;
    
    -- Get booking details
    SELECT user_id, station_id INTO v_user_id, v_station_id
    FROM bookings
    WHERE id = p_booking_id;
    
    IF v_user_id IS NULL THEN
        SET p_result = 'ERROR: Booking not found';
    ELSE
        -- Calculate cost
        SET v_total_cost = calculate_charging_cost(p_energy_kwh, v_station_id);
        
        -- Update booking status and cost
        UPDATE bookings 
        SET status = 'completed', total_cost = v_total_cost
        WHERE id = p_booking_id;
        
        -- Insert charging log
        INSERT INTO charging_logs (booking_id, energy_used_kwh, charging_start, charging_end, duration_minutes)
        VALUES (p_booking_id, p_energy_kwh, NOW(), NOW(), 0);
        
        SET p_result = 'SUCCESS: Booking completed. Cost: ' || v_total_cost;
    END IF;
    
    COMMIT;
END //
DELIMITER ;

-- PROCEDURE 3: Generate user report (CURSOR example for iterating through data)
DELIMITER //
CREATE PROCEDURE generate_user_report()
BEGIN
    DECLARE v_user_id INT;
    DECLARE v_user_name VARCHAR(100);
    DECLARE v_total_bookings INT;
    DECLARE v_total_energy FLOAT;
    DECLARE v_done INT DEFAULT FALSE;
    
    DECLARE user_cursor CURSOR FOR
        SELECT id, name FROM users WHERE role = 'user';
    
    DECLARE CONTINUE HANDLER FOR NOT FOUND 
        SET v_done = TRUE;
    
    OPEN user_cursor;
    
    read_loop: LOOP
        FETCH user_cursor INTO v_user_id, v_user_name;
        
        IF v_done THEN
            LEAVE read_loop;
        END IF;
        
        SELECT COUNT(*) INTO v_total_bookings 
        FROM bookings 
        WHERE user_id = v_user_id;
        
        SET v_total_energy = get_user_total_energy(v_user_id);
        
        SELECT v_user_id AS user_id, v_user_name AS user_name, 
               v_total_bookings AS total_bookings, 
               v_total_energy AS total_energy_kwh;
    END LOOP;
    
    CLOSE user_cursor;
END //
DELIMITER ;

-- ============ TRIGGERS ============

-- TRIGGER 1: Update available slots when booking is created
DELIMITER //
CREATE TRIGGER decrease_available_slots AFTER INSERT ON bookings
FOR EACH ROW
BEGIN
    UPDATE charging_stations
    SET available_slots = available_slots - 1
    WHERE id = NEW.station_id;
    
    INSERT INTO audit_log (action, table_name, record_id, new_value)
    VALUES ('INSERT', 'bookings', NEW.id, CONCAT('Booking created for station ', NEW.station_id));
END //
DELIMITER ;

-- TRIGGER 2: Update available slots when booking is cancelled
DELIMITER //
CREATE TRIGGER increase_available_slots AFTER UPDATE ON bookings
FOR EACH ROW
BEGIN
    IF NEW.status = 'cancelled' AND OLD.status != 'cancelled' THEN
        UPDATE charging_stations
        SET available_slots = available_slots + 1
        WHERE id = NEW.station_id;
        
        INSERT INTO audit_log (action, table_name, record_id, old_value, new_value)
        VALUES ('UPDATE', 'bookings', NEW.id, OLD.status, NEW.status);
    END IF;
END //
DELIMITER ;

-- TRIGGER 3: Log when charging logs are created
DELIMITER //
CREATE TRIGGER log_charging_session AFTER INSERT ON charging_logs
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (action, table_name, record_id, new_value)
    VALUES ('INSERT', 'charging_logs', NEW.id, CONCAT('Energy used: ', NEW.energy_used_kwh, ' kWh'));
END //
DELIMITER ;

-- ============ COMPLEX QUERIES WITH SUBQUERIES AND JOINS ============

-- QUERY 1: Subquery - Find stations with above-average bookings
-- SELECT * FROM charging_stations cs 
-- WHERE cs.id IN (
--     SELECT station_id FROM bookings 
--     GROUP BY station_id 
--     HAVING COUNT(*) > (
--         SELECT AVG(booking_count) FROM (
--             SELECT COUNT(*) as booking_count FROM bookings GROUP BY station_id
--         ) avg_bookings
--     )
-- );

-- QUERY 2: Subquery with JOIN - Users who spent more than average
-- SELECT u.id, u.name, SUM(b.total_cost) as total_spent
-- FROM users u
-- INNER JOIN bookings b ON u.id = b.user_id
-- WHERE b.total_cost > (SELECT AVG(total_cost) FROM bookings WHERE total_cost IS NOT NULL)
-- GROUP BY u.id, u.name
-- ORDER BY total_spent DESC;

-- QUERY 3: Multiple JOINS with aggregate functions
-- SELECT 
--     cs.station_name,
--     u.name,
--     COUNT(b.id) as booking_count,
--     SUM(cl.energy_used_kwh) as total_energy
-- FROM charging_stations cs
-- INNER JOIN bookings b ON cs.id = b.station_id
-- INNER JOIN users u ON b.user_id = u.id
-- LEFT JOIN charging_logs cl ON b.id = cl.booking_id
-- GROUP BY cs.id, cs.station_name, u.id, u.name
-- HAVING COUNT(b.id) > 1;

-- QUERY 4: SET OPERATIONS - UNION (combine completed and active bookings with different formats)
-- SELECT DATE_FORMAT(booking_date, '%Y-%m-%d') as date, COUNT(*) as completed
-- FROM bookings WHERE status = 'completed'
-- GROUP BY booking_date
-- UNION
-- SELECT DATE_FORMAT(booking_date, '%Y-%m-%d') as date, COUNT(*) as active
-- FROM bookings WHERE status = 'booked'
-- GROUP BY booking_date;

-- QUERY 5: SET OPERATIONS - UNION ALL (all users who made bookings or are admins)
-- SELECT id, name, email FROM users WHERE role = 'admin'
-- UNION ALL
-- SELECT DISTINCT u.id, u.name, u.email FROM users u
-- INNER JOIN bookings b ON u.id = b.user_id;

-- QUERY 6: Complex nested subquery with EXISTS
-- SELECT u.name, u.email FROM users u
-- WHERE EXISTS (
--     SELECT 1 FROM bookings b 
--     WHERE b.user_id = u.id 
--     AND b.status = 'completed'
--     AND PATH_LENGTH(b.booking_date) >= 30
-- );

