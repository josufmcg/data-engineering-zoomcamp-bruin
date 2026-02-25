"""@bruin

name: ingestion.trips
connection: duckdb-default

materialization:
  type: table
  strategy: append
image: python:3.11

secrets:
  - key: duckdb-default
    inject_as: duckdb-default

columns:
  - name: VendorID
    type: integer
    description: vendor id assigned by TLC
  - name: tpep_pickup_datetime
    type: timestamp
    description: pickup timestamp for the trip
  - name: tpep_dropoff_datetime
    type: timestamp
    description: dropoff timestamp for the trip
  - name: passenger_count
    type: integer
  - name: trip_distance
    type: double
  - name: RatecodeID
    type: integer
  - name: store_and_fwd_flag
    type: string
  - name: PULocationID
    type: integer
  - name: DOLocationID
    type: integer
  - name: payment_type
    type: integer
  - name: fare_amount
    type: double
  - name: extra
    type: double
  - name: mta_tax
    type: double
  - name: tip_amount
    type: double
  - name: tolls_amount
    type: double
  - name: improvement_surcharge
    type: double
  - name: total_amount
    type: double
  - name: congestion_surcharge
    type: double
  - name: airport_fee
    type: double
  - name: taxi_type
    type: string
    description: which taxi fleet the row belongs to (yellow/green)
  - name: extracted_at
    type: timestamp
    description: timestamp when the file was read and concatenated

@bruin"""

import os
import json
from datetime import datetime
from typing import Iterable

import pandas as pd


# the materialize function is executed by Bruin when the asset runs
# it should return a pandas DataFrame (or list of dicts) which Bruin will
# load into the specified connection according to the materialization
# block above.
def materialize():
    """Fetch raw NYC taxi parquet files from the public TLC endpoint.

    The pipeline provides the following environment variables:
    - BRUIN_START_DATE / BRUIN_END_DATE : strings in YYYY-MM-DD format
    - BRUIN_VARS : JSON string containing pipeline variables (see pipeline.yml)

    We read any `taxi_types` specified in the vars and iterate the monthly
    date range to build a list of URLs.  Each parquet file is read with
    ``pandas.read_parquet`` so the raw schema is preserved.  We add two
    helper columns: ``taxi_type`` (so downstream staging can join on it) and
    ``extracted_at`` (UTC timestamp when the file was read).
    """

    # parse the window
    start_date = datetime.fromisoformat(os.environ["BRUIN_START_DATE"])
    end_date = datetime.fromisoformat(os.environ["BRUIN_END_DATE"])

    # parse pipeline variables
    vars_raw = os.environ.get("BRUIN_VARS", "{}")
    vars_dict = json.loads(vars_raw)
    taxi_types = vars_dict.get("taxi_types", [])

    # helper generator to iterate first day of each month in the window
    def month_iter(start: datetime, end: datetime) -> Iterable[datetime]:
        cur = start.replace(day=1)
        while cur <= end:
            yield cur
            # advance one month
            if cur.month == 12:
                cur = cur.replace(year=cur.year + 1, month=1)
            else:
                cur = cur.replace(month=cur.month + 1)

    frames: list[pd.DataFrame] = []

    base_url = "https://d37ci6vzurychx.cloudfront.net/trip-data"
    for month in month_iter(start_date, end_date):
        ym = month.strftime("%Y-%m")
        for taxi in taxi_types:
            url = f"{base_url}/{taxi}_tripdata_{ym}.parquet"
            try:
                df = pd.read_parquet(url)
                df["taxi_type"] = taxi
                frames.append(df)
            except Exception as err:
                # network glitches can happen; log and continue
                print(f"warning: failed to read {url}: {err}")

    if frames:
        result = pd.concat(frames, ignore_index=True)
    else:
        # return an empty dataframe with the expected columns so downstream
        # assets don't break
        result = pd.DataFrame()

    result["extracted_at"] = pd.Timestamp.utcnow()
    return result
