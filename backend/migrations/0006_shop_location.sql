ALTER TABLE shops
    ADD COLUMN latitude DOUBLE PRECISION,
    ADD COLUMN longitude DOUBLE PRECISION,
    ADD CONSTRAINT shops_location_complete CHECK ((latitude IS NULL) = (longitude IS NULL)),
    ADD CONSTRAINT shops_location_range CHECK (
        latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180
    );
