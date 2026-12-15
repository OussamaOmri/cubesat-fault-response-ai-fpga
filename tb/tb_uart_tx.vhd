library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Loopback: uart_tx -> uart_rx. Checks data, and that busy lasts exactly 10 bit times.
entity tb_uart_tx is end;

architecture sim of tb_uart_tx is
  constant CPB   : positive := 109;
  constant CLK_P : time := 10 ns;
  constant N     : natural := 20;
  type byte_log_t is array (0 to 63) of std_logic_vector(7 downto 0);

  signal clk, rst : std_logic := '0';
  signal line     : std_logic;
  signal tx_data  : std_logic_vector(7 downto 0) := (others => '0');
  signal start, busy : std_logic := '0';
  signal rx_data  : std_logic_vector(7 downto 0);
  signal valid, frame_err : std_logic;
  signal n_valid, n_err : natural := 0;
  signal rx_log   : byte_log_t := (others => (others => '0'));
  signal busy_clks : natural := 0;
  signal busy_max  : natural := 0;
begin
  clk <= not clk after CLK_P / 2;

  tx_dut : entity work.uart_tx generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, rst => rst, data => tx_data, start => start, tx => line, busy => busy);
  rx_dut : entity work.uart_rx generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, rst => rst, rx => line, data => rx_data, valid => valid, frame_err => frame_err);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      if valid = '1' then rx_log(n_valid) <= rx_data; n_valid <= n_valid + 1; end if;
      if frame_err = '1' then n_err <= n_err + 1; end if;
      if busy = '1' then
        busy_clks <= busy_clks + 1;
      else
        if busy_clks /= 0 then
          assert busy_clks = 10 * CPB report "busy length is not 10 bit times" severity failure;
          busy_max <= busy_clks;
        end if;
        busy_clks <= 0;
      end if;
    end if;
  end process;

  stim : process
    function pattern(i : natural) return std_logic_vector is
    begin
      case i is
        when 0 => return x"A5";
        when 1 => return x"5A";
        when 2 => return x"00";
        when 3 => return x"FF";
        when others => return std_logic_vector(to_unsigned((i * 37 + 11) mod 256, 8));
      end case;
    end function;
  begin
    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;
    for i in 0 to N - 1 loop
      tx_data <= pattern(i);
      start <= '1'; wait for CLK_P; start <= '0';
      wait until busy = '0' for 12 * CPB * CLK_P;
      wait for 3 * CLK_P;
    end loop;
    wait for 5 * CPB * CLK_P;
    assert n_valid = N and n_err = 0 report "loopback count wrong" severity failure;
    for i in 0 to N - 1 loop
      assert rx_log(i) = pattern(i) report "loopback data mismatch at " & integer'image(i) severity failure;
    end loop;
    assert busy_max = 10 * CPB report "busy was never measured" severity failure;
    assert line = '1' report "line must idle high" severity failure;
    report "TB_PASS";
    finish;
    wait;
  end process;
end;
