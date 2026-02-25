/* @bruin

# Docs:
# - Materialization: https://getbruin.com/docs/bruin/assets/materialization
# - Quality checks (built-ins): https://getbruin.com/docs/bruin/quality/available_checks
# - Custom checks: https://getbruin.com/docs/bruin/quality/custom

# asset name and platform have been configured
name: staging.trips
# platform type: duckdb.sql
# docs: https://getbruin.com/docs/bruin/assets/sql
type: duckdb.sql

# dependencies must be declared above; this asset uses ingestion.trips and payment_lookup
depends:
  - ingestion.trips
  - ingestion.payment_lookup

# use a simple full rebuild strategy so the table is created on first run
materialization:
  type: table
  # strategy choices are documented here:
  # https://getbruin.com/docs/bruin/assets/materialization
  # create+replace will drop the table if it exists and then recreate it
  strategy: create+replace

# define the schema of the staging output and a handful of quality checks
columns:
  - name: vendor_id
    type: integer
    description: vendor id assigned by TLC
    checks:
      - name: not_null
  - name: tpep_pickup_datetime
    type: timestamp
    description: pickup timestamp (incremental key)
    primary_key: true
    nullable: false
    checks:
      - name: not_null
  - name: tpep_dropoff_datetime
    type: timestamp
    checks:
      - name: not_null
  - name: passenger_count
    type: integer
    checks:
      - name: non_negative
  - name: trip_distance
    type: double
    checks:
      - name: non_negative
  - name: payment_type
    type: integer
    description: numeric payment code
    checks:
      - name: not_null
  - name: fare_amount
    type: double
    checks:
      - name: non_negative
  - name: taxi_type
    type: string
    description: fleet (yellow/green)
  - name: payment_type_name
    type: string
    description: lookup from payment table

# a simple custom check ensures the table isn't empty
# docs: https://getbruin.com/docs/bruin/quality/custom
custom_checks:
  - name: row_count_positive
    description: Ensure the staging table has at least one row
    query: |
      SELECT COUNT(*) FROM staging.trips
    value: 2963801

@bruin */

-- staging query
-- dedupe the raw data and join the payment lookup for a human-readable name

WITH src AS (
    SELECT DISTINCT
        vendor_id,
        tpep_pickup_datetime,
        tpep_dropoff_datetime,
        passenger_count,
        trip_distance,
        ratecode_id,
        store_and_fwd_flag,
        pu_location_id,
        do_location_id,
        payment_type,
        fare_amount,
        extra,
        mta_tax,
        tip_amount,
        tolls_amount,
        improvement_surcharge,
        total_amount,
        congestion_surcharge,
        airport_fee,
        taxi_type,
        extracted_at
    FROM ingestion.trips
    WHERE tpep_pickup_datetime IS NOT NULL
      AND fare_amount >= 0
      AND total_amount >= 0
)

SELECT
    s.*,
    p.payment_type_name
FROM src s
LEFT JOIN ingestion.payment_lookup p
  ON s.payment_type = p.payment_type_id;
