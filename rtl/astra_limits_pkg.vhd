package astra_limits_pkg is
  type int_arr is array (natural range <>) of integer;
  -- PLACEHOLDER limits per channel, in raw int16 units. Real values come from percentiles of
  -- healthy telemetry once the dataset analysis is done.
  constant LIMIT_MIN : int_arr(0 to 3) := (0, -500, 0, 0);
  constant LIMIT_MAX : int_arr(0 to 3) := (1000, 500, 4095, 100);
  constant MAX_STEP  : int_arr(0 to 3) := (100, 50, 500, 10);
end package;
