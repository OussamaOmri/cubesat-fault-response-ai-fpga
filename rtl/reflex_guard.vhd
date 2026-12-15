library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.astra_limits_pkg.all;

-- Per-channel limit, rate and stuck checks on TELEM samples. No model involved.
-- Severity: limit break 6, rate break 8, stuck sensor 5; the highest one that applies is reported.
-- Samples flagged invalid or on a channel >= N_CH are ignored and never touch the history.
-- A stuck or out-of-range sensor trips on every further sample, so the FSM keeps seeing it.
entity reflex_guard is
  generic (N_CH : positive := 4; STUCK_N : positive := 8);
  port (
    clk, rst       : in  std_logic;
    tel_ok         : in  std_logic;
    tel_ch         : in  std_logic_vector(7 downto 0);
    tel_val        : in  signed(15 downto 0);
    tel_valid_flag : in  std_logic;
    trip           : out std_logic;
    sev            : out std_logic_vector(3 downto 0);
    trip_ch        : out std_logic_vector(7 downto 0)
  );
end;

architecture rtl of reflex_guard is
  type int_vec is array (0 to N_CH - 1) of integer range -32768 to 32767;
  type run_vec is array (0 to N_CH - 1) of natural range 0 to 255;
  signal last : int_vec := (others => 0);
  signal run  : run_vec := (others => 0);        -- 0 = no history yet; else length of the equal-value run
begin
  assert N_CH <= LIMIT_MIN'length report "astra_limits_pkg has fewer channels than N_CH" severity failure;

  process (clk)
    variable ch, s, r : natural;
    variable v : integer;
  begin
    if rising_edge(clk) then
      trip <= '0';
      sev  <= x"0";
      if rst = '1' then
        run <= (others => 0);
      elsif tel_ok = '1' and tel_valid_flag = '1' and unsigned(tel_ch) < N_CH then
        ch := to_integer(unsigned(tel_ch));
        v  := to_integer(tel_val);
        s  := 0;
        if v < LIMIT_MIN(ch) or v > LIMIT_MAX(ch) then s := 6; end if;
        if run(ch) = 0 then
          r := 1;
        else
          if abs (v - last(ch)) > MAX_STEP(ch) then s := 8; end if;
          if v = last(ch) then
            if run(ch) < 255 then r := run(ch) + 1; else r := 255; end if;
          else
            r := 1;
          end if;
        end if;
        if r >= STUCK_N and s < 5 then s := 5; end if;
        last(ch) <= v;
        run(ch)  <= r;
        if s > 0 then
          trip    <= '1';
          sev     <= std_logic_vector(to_unsigned(s, 4));
          trip_ch <= tel_ch;
        end if;
      end if;
    end if;
  end process;
end;
