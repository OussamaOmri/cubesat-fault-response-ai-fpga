library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;

entity tb_watchdog is end;

architecture sim of tb_watchdog is
  constant CLK_P : time := 10 ns;
  constant T     : positive := 100;
  signal clk, rst : std_logic := '0';
  signal alive : std_logic := '0';
  signal silent : std_logic;
  signal ever_silent : boolean := false;
  signal watch_on : boolean := false;
begin
  clk <= not clk after CLK_P / 2;
  dut : entity work.watchdog generic map (TIMEOUT_CLKS => T)
    port map (clk => clk, rst => rst, alive => alive, silent => silent);

  process (clk) begin
    if rising_edge(clk) and watch_on and silent = '1' then ever_silent <= true; end if;
  end process;

  stim : process
    procedure pulse is begin alive <= '1'; wait for CLK_P; alive <= '0'; end procedure;
  begin
    rst <= '1'; wait for 3 * CLK_P; rst <= '0';

    -- 1. never heard from the brain: silent after about T clocks, not before
    wait for (T - 5) * CLK_P;
    assert silent = '0' report "silent too early after reset" severity failure;
    wait for 10 * CLK_P;
    assert silent = '1' report "no silent after timeout from reset" severity failure;

    -- 2. one alive clears it
    pulse; wait for 3 * CLK_P;
    assert silent = '0' report "alive must clear silent" severity failure;

    -- 3. alive every T-1 clocks keeps it quiet
    watch_on <= true;
    for i in 1 to 10 loop
      wait for (T - 10) * CLK_P; pulse;       -- includes the 3 clocks already waited before the loop
    end loop;
    wait for 1 * CLK_P;
    assert not ever_silent report "silent although alive arrived in time" severity failure;
    watch_on <= false;

    -- 4. stops again: silent after about T clocks
    wait for (T - 5) * CLK_P;
    assert silent = '0' report "silent too early after last alive" severity failure;
    wait for 10 * CLK_P;
    assert silent = '1' report "no silent after last alive" severity failure;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
