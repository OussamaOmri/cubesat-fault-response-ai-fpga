library ieee;
use ieee.std_logic_1164.all;

-- silent goes high about TIMEOUT_CLKS clocks after reset or the last alive pulse, and low on the next alive.
entity watchdog is
  generic (TIMEOUT_CLKS : positive := 50_000_000);   -- 500 ms at 100 MHz
  port (
    clk, rst : in  std_logic;
    alive    : in  std_logic;
    silent   : out std_logic
  );
end;

architecture rtl of watchdog is
  signal cnt : natural range 0 to TIMEOUT_CLKS := 0;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        cnt <= 0; silent <= '0';
      elsif alive = '1' then
        cnt <= 0; silent <= '0';
      elsif cnt = TIMEOUT_CLKS then
        silent <= '1';
      else
        cnt <= cnt + 1;
      end if;
    end if;
  end process;
end;
