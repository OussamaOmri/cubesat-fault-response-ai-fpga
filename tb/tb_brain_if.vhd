library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_brain_if is end;

architecture sim of tb_brain_if is
  constant CLK_P : time := 10 ns;
  signal clk, rst : std_logic := '0';
  signal frame_ok : std_logic := '0';
  signal payload  : std_logic_vector(47 downto 0) := (others => '0');
  signal alive, assess_valid : std_logic;
  signal subsys, sev : std_logic_vector(3 downto 0);
  signal class_id, risk, horizon, seq_echo, seq_gap : std_logic_vector(7 downto 0);
  signal n_alive, n_assess : natural := 0;

  function mk(ver, typ : natural; seq : natural; subsev, cls, rsk, hor : natural) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(ver, 4)) & std_logic_vector(to_unsigned(typ, 4)) &
           std_logic_vector(to_unsigned(seq, 8)) & std_logic_vector(to_unsigned(subsev, 8)) &
           std_logic_vector(to_unsigned(cls, 8)) & std_logic_vector(to_unsigned(rsk, 8)) &
           std_logic_vector(to_unsigned(hor, 8));
  end function;
begin
  clk <= not clk after CLK_P / 2;
  dut : entity work.brain_if
    port map (clk => clk, rst => rst, frame_ok => frame_ok, payload => payload,
              alive => alive, assess_valid => assess_valid, subsys => subsys, sev => sev,
              class_id => class_id, risk => risk, horizon => horizon, seq_echo => seq_echo, seq_gap => seq_gap);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      if alive = '1' then n_alive <= n_alive + 1; end if;
      if assess_valid = '1' then n_assess <= n_assess + 1; end if;
    end if;
  end process;

  stim : process
    procedure send(p : std_logic_vector(47 downto 0)) is
    begin
      payload <= p; frame_ok <= '1'; wait for CLK_P; frame_ok <= '0'; wait for 3 * CLK_P;
    end procedure;
    procedure assess(seq : natural) is begin send(mk(1, 1, seq, 16#23#, 16#07#, 16#C8#, 16#03#)); end procedure;
  begin
    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;

    -- 1. first ASSESS: fields map exactly
    assess(5);
    assert n_assess = 1 and n_alive = 1 report "first assess" severity failure;
    assert subsys = x"2" and sev = x"3" and class_id = x"07" and risk = x"C8" and horizon = x"03" and seq_echo = x"05"
      report "field mapping" severity failure;

    -- 2. next seq: no gap
    assess(6);
    assert n_assess = 2 and seq_gap = x"00" report "consecutive seq" severity failure;

    -- 3. duplicate seq: ignored, not alive
    assess(6);
    assert n_assess = 2 and n_alive = 2 report "duplicate must be ignored" severity failure;

    -- 4. jump: accepted, gap counted
    assess(9);
    assert n_assess = 3 and seq_gap = x"01" report "seq jump" severity failure;

    -- 5. heartbeat: alive only
    send(mk(1, 2, 10, 0, 0, 0, 0));
    assert n_alive = 4 and n_assess = 3 report "heartbeat" severity failure;

    -- 6. wrong version / unknown type: nothing, and last_seq untouched
    send(mk(2, 1, 11, 16#23#, 1, 1, 1));
    send(mk(1, 3, 11, 16#23#, 1, 1, 1));
    assert n_alive = 4 and n_assess = 3 report "foreign frames must be ignored" severity failure;
    assess(11);
    assert n_assess = 4 and seq_gap = x"01" report "seq 11 after ignored frames" severity failure;

    -- 7. wrap 255 -> 0 is consecutive
    assess(255);                       -- jump from 11: gap becomes 2
    assert seq_gap = x"02" report "jump to 255" severity failure;
    assess(0);
    assert seq_gap = x"02" and n_assess = 6 report "wrap must not count as gap" severity failure;

    -- 8. gap counter saturates at 255
    for i in 1 to 300 loop
      assess((i * 2) mod 256);
    end loop;
    assert seq_gap = x"FF" report "gap must saturate" severity failure;
    assess(77);
    assert seq_gap = x"FF" report "gap must stay saturated" severity failure;

    -- 9. reset clears the sequence memory
    rst <= '1'; wait for 2 * CLK_P; rst <= '0'; wait for 2 * CLK_P;
    assess(77);
    assert seq_gap = x"00" report "reset must clear gap and sequence memory" severity failure;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
