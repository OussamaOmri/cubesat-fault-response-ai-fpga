library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_arbiter is end;

architecture sim of tb_arbiter is
  constant CLK_P  : time := 10 ns;
  constant WINDOW : positive := 100;
  signal clk, rst : std_logic := '0';
  signal guard_trip, assess_valid : std_logic := '0';
  signal guard_sev, assess_sev : std_logic_vector(3 downto 0) := x"0";
  signal assess_risk : std_logic_vector(7 downto 0) := x"00";
  signal target_valid : std_logic;
  signal target_sev : std_logic_vector(3 downto 0);
  signal n_out : natural := 0;
  signal last_out : std_logic_vector(3 downto 0) := x"0";
begin
  clk <= not clk after CLK_P / 2;
  dut : entity work.arbiter
    generic map (RISK_THRESHOLD => 128, AGREE_WINDOW_CLKS => WINDOW)
    port map (clk => clk, rst => rst, guard_trip => guard_trip, guard_sev => guard_sev,
              assess_valid => assess_valid, assess_sev => assess_sev, assess_risk => assess_risk,
              target_valid => target_valid, target_sev => target_sev);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      if target_valid = '1' then n_out <= n_out + 1; last_out <= target_sev; end if;
    end if;
  end process;

  stim : process
    variable before : natural;
    procedure g(s : natural) is
    begin guard_sev <= std_logic_vector(to_unsigned(s, 4)); guard_trip <= '1'; wait for CLK_P; guard_trip <= '0'; wait for 2 * CLK_P; end procedure;
    procedure m(s, r : natural) is
    begin
      assess_sev <= std_logic_vector(to_unsigned(s, 4)); assess_risk <= std_logic_vector(to_unsigned(r, 8));
      assess_valid <= '1'; wait for CLK_P; assess_valid <= '0'; wait for 2 * CLK_P;
    end procedure;
    procedure both(gs, ms, r : natural) is
    begin
      guard_sev <= std_logic_vector(to_unsigned(gs, 4)); assess_sev <= std_logic_vector(to_unsigned(ms, 4));
      assess_risk <= std_logic_vector(to_unsigned(r, 8));
      guard_trip <= '1'; assess_valid <= '1'; wait for CLK_P; guard_trip <= '0'; assess_valid <= '0'; wait for 2 * CLK_P;
    end procedure;
    procedure quiet is begin wait for (WINDOW + 50) * CLK_P; end procedure;
    procedure expect(s : natural; msg : string) is
    begin
      assert n_out = before + 1 report msg & ": expected exactly one output" severity failure;
      assert last_out = std_logic_vector(to_unsigned(s, 4)) report msg & ": wrong severity" severity failure;
    end procedure;
  begin
    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;

    before := n_out; m(10, 100); assert n_out = before report "risk below threshold must not act" severity failure;
    before := n_out; m(7, 255);  assert n_out = before report "severity below 8 must not act" severity failure;
    before := n_out; m(10, 128); expect(10, "model alone at threshold"); quiet;
    before := n_out; g(5);       expect(5, "guard alone"); quiet;

    before := n_out; both(9, 10, 200);  expect(11, "same bucket, same clock: max + 1"); quiet;
    before := n_out; both(5, 10, 200);  expect(5, "different buckets: guard wins"); quiet;
    before := n_out; both(15, 15, 255); expect(15, "cap at 15"); quiet;

    -- agreement across time, inside the window
    before := n_out; g(9);  expect(9, "guard first"); wait for 40 * CLK_P;
    before := n_out; m(10, 200); expect(11, "model inside window agrees with live guard"); quiet;
    -- outside the window: no memory
    before := n_out; g(9);  expect(9, "guard again"); quiet;
    before := n_out; m(10, 200); expect(10, "model after window acts alone"); quiet;

    -- model first, then guard in a different bucket inside the window: guard wins
    before := n_out; m(10, 200); expect(10, "model first"); wait for 40 * CLK_P;
    before := n_out; g(5); expect(5, "guard in other bucket wins"); quiet;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
