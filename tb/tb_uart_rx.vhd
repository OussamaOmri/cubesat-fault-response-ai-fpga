library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;

entity tb_uart_rx is end;

architecture sim of tb_uart_rx is
  constant CPB   : positive := 109;
  constant CLK_P : time := 10 ns;
  type byte_log_t is array (0 to 63) of std_logic_vector(7 downto 0);

  signal clk, rst : std_logic := '0';
  signal rx       : std_logic := '1';
  signal data     : std_logic_vector(7 downto 0);
  signal valid, frame_err : std_logic;
  signal n_valid, n_err : natural := 0;
  signal rx_log : byte_log_t := (others => (others => '0'));

  procedure send_byte(signal line : out std_logic; b : std_logic_vector(7 downto 0);
                      stop : std_logic; bit_clks : positive) is
  begin
    line <= '0'; wait for bit_clks * CLK_P;
    for i in 0 to 7 loop
      line <= b(i); wait for bit_clks * CLK_P;
    end loop;
    line <= stop; wait for bit_clks * CLK_P;
    line <= '1';
  end procedure;
begin
  clk <= not clk after CLK_P / 2;

  dut : entity work.uart_rx
    generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, rst => rst, rx => rx, data => data, valid => valid, frame_err => frame_err);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      if valid = '1' then
        rx_log(n_valid) <= data;
        n_valid <= n_valid + 1;
      end if;
      if frame_err = '1' then
        n_err <= n_err + 1;
      end if;
    end if;
  end process;

  stim : process
  begin
    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;

    -- 1. three bytes back to back
    send_byte(rx, x"A5", '1', CPB);
    send_byte(rx, x"00", '1', CPB);
    send_byte(rx, x"FF", '1', CPB);
    wait for 10 * CLK_P;
    assert n_valid = 3 and n_err = 0 report "back-to-back: wrong counts" severity failure;
    assert rx_log(0) = x"A5" and rx_log(1) = x"00" and rx_log(2) = x"FF"
      report "back-to-back: wrong data" severity failure;

    -- 2. stop bit low gives frame_err and no valid
    send_byte(rx, x"5A", '0', CPB);
    wait for 5 * CPB * CLK_P;
    assert n_valid = 3 and n_err = 1 report "framing error not flagged once" severity failure;

    -- 3. byte after the error (with idle gap) still decodes
    send_byte(rx, x"3C", '1', CPB);
    wait for 10 * CLK_P;
    assert n_valid = 4 and rx_log(3) = x"3C" report "byte after framing error lost" severity failure;

    -- 4. 3-clock glitch on an idle line is ignored
    rx <= '0'; wait for 3 * CLK_P; rx <= '1'; wait for 3 * CPB * CLK_P;
    assert n_valid = 4 and n_err = 1 report "glitch produced an event" severity failure;
    send_byte(rx, x"81", '1', CPB);
    wait for 10 * CLK_P;
    assert n_valid = 5 and rx_log(4) = x"81" report "byte after glitch lost" severity failure;

    -- 5. sender baud 1 % slow and 1 % fast still decodes
    send_byte(rx, x"A5", '1', CPB + 1);
    wait for 10 * CLK_P;
    send_byte(rx, x"5A", '1', CPB - 1);
    wait for 10 * CLK_P;
    assert n_valid = 7 and rx_log(5) = x"A5" and rx_log(6) = x"5A"
      report "baud tolerance failed" severity failure;

    -- 6. line stuck low for 20 bit times: exactly one framing error, then recovery
    rx <= '0'; wait for 20 * CPB * CLK_P; rx <= '1'; wait for 3 * CPB * CLK_P;
    assert n_err = 2 and n_valid = 7 report "stuck-low line: expected exactly one new error" severity failure;
    send_byte(rx, x"11", '1', CPB);
    wait for 10 * CLK_P;
    assert n_valid = 8 and rx_log(7) = x"11" report "no recovery after stuck-low line" severity failure;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
