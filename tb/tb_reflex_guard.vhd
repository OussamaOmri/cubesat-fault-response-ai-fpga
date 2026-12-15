library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_reflex_guard is end;

architecture sim of tb_reflex_guard is
  constant CLK_P : time := 10 ns;
  signal clk, rst : std_logic := '0';
  signal tel_ok, tel_flag : std_logic := '0';
  signal tel_ch : std_logic_vector(7 downto 0) := (others => '0');
  signal tel_val : signed(15 downto 0) := (others => '0');
  signal trip : std_logic;
  signal sev : std_logic_vector(3 downto 0);
  signal trip_ch : std_logic_vector(7 downto 0);
  signal n_trip : natural := 0;
  signal last_sev : std_logic_vector(3 downto 0) := x"0";
  signal last_ch : std_logic_vector(7 downto 0) := x"00";
begin
  clk <= not clk after CLK_P / 2;
  dut : entity work.reflex_guard
    generic map (N_CH => 4, STUCK_N => 4)
    port map (clk => clk, rst => rst, tel_ok => tel_ok, tel_ch => tel_ch, tel_val => tel_val,
              tel_valid_flag => tel_flag, trip => trip, sev => sev, trip_ch => trip_ch);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      if trip = '1' then n_trip <= n_trip + 1; last_sev <= sev; last_ch <= trip_ch; end if;
    end if;
  end process;

  stim : process
    variable before : natural;
    procedure sample(ch : natural; v : integer; flag : std_logic := '1') is
    begin
      tel_ch <= std_logic_vector(to_unsigned(ch, 8)); tel_val <= to_signed(v, 16); tel_flag <= flag;
      tel_ok <= '1'; wait for CLK_P; tel_ok <= '0'; wait for 3 * CLK_P;
    end procedure;
    procedure expect_no_trip(msg : string) is
    begin assert n_trip = before report msg severity failure; end procedure;
    procedure expect_trip(s : natural; ch : natural; msg : string) is
    begin
      assert n_trip = before + 1 report msg & ": expected one trip" severity failure;
      assert last_sev = std_logic_vector(to_unsigned(s, 4)) report msg & ": wrong severity" severity failure;
      assert last_ch = std_logic_vector(to_unsigned(ch, 8)) report msg & ": wrong channel" severity failure;
    end procedure;
  begin
    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;

    -- 1. slow in-range samples, boundary value equal to the max is allowed
    before := n_trip;
    sample(0, 900); sample(0, 950); sample(0, 1000);
    expect_no_trip("in range incl. boundary");

    -- 2. just above max, small step: limit break (6)
    before := n_trip; sample(0, 1020); expect_trip(6, 0, "limit break");

    -- 3. in-range value after a big jump: rate break (8)
    before := n_trip; sample(0, 500); expect_trip(8, 0, "rate break");

    -- 4. stuck sensor: trips from the 4th equal sample on, and keeps tripping
    before := n_trip; sample(2, 100); sample(2, 100); sample(2, 100);
    expect_no_trip("stuck before STUCK_N");
    before := n_trip; sample(2, 100); expect_trip(5, 2, "stuck at STUCK_N");
    before := n_trip; sample(2, 100); expect_trip(5, 2, "stuck persists");

    -- 5. channels are independent: other channel samples do not break the run on channel 3
    before := n_trip;
    sample(3, 10); sample(1, 0); sample(3, 10); sample(1, 20); sample(3, 10);
    expect_no_trip("interleaved, run not yet long enough");
    before := n_trip; sample(1, 40); sample(3, 10);
    assert n_trip = before + 1 and last_sev = x"5" and last_ch = x"03" report "interleaved stuck on ch3" severity failure;

    -- 6. out of range and stuck at the same time: limit (6) wins over stuck (5); first one also has a rate break (8)
    before := n_trip; sample(3, 150); expect_trip(8, 3, "jump out of range = rate + limit");
    before := n_trip; sample(3, 150); expect_trip(6, 3, "limit while repeating");
    sample(3, 150);
    before := n_trip; sample(3, 150); expect_trip(6, 3, "limit stays 6 when stuck also true");

    -- 7. limit and rate on the same sample report the higher (8)
    before := n_trip; sample(1, 600); expect_trip(8, 1, "limit + rate");

    -- 8. channel outside N_CH is ignored
    before := n_trip; sample(200, 30000); expect_no_trip("channel 200");

    -- 9. samples flagged invalid are ignored and do not update history
    before := n_trip; sample(0, 5000, '0'); expect_no_trip("invalid sample");
    sample(0, 520); expect_no_trip("history unchanged by invalid sample");

    -- 10. no telemetry for a long time: no repeated trips, no stuck output
    before := n_trip; wait for 10000 * CLK_P;
    assert n_trip = before and trip = '0' report "trip must stay low without telemetry" severity failure;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
