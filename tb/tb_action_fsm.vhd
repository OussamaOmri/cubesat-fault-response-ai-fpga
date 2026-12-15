library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.astra_pkg.all;

entity tb_action_fsm is end;

architecture sim of tb_action_fsm is
  constant CLK_P : time := 10 ns;
  constant HOLD  : positive := 50;
  type st_log_t is array (0 to 31) of state_t;
  type t_log_t  is array (0 to 31) of natural;

  signal clk, rst : std_logic := '0';
  signal target_valid, silent, alive : std_logic := '0';
  signal target_sev : std_logic_vector(3 downto 0) := x"0";
  signal state : state_t;
  signal rail_mask : std_logic_vector(3 downto 0);
  signal state_changed : std_logic;
  signal cyc : natural := 0;
  signal n_chg : natural := 0;
  signal st_log : st_log_t := (others => NORMAL);
  signal t_log  : t_log_t := (others => 0);
begin
  clk <= not clk after CLK_P / 2;
  dut : entity work.action_fsm
    generic map (HOLD_CLKS => HOLD, GOOD_TO_LEAVE_SAFE => 3)
    port map (clk => clk, rst => rst, target_valid => target_valid, target_sev => target_sev,
              silent => silent, alive => alive, state => state, rail_mask => rail_mask,
              state_changed => state_changed);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      cyc <= cyc + 1;
      if state_changed = '1' then
        st_log(n_chg) <= state; t_log(n_chg) <= cyc; n_chg <= n_chg + 1;
      end if;
    end if;
  end process;

  stim : process
    variable k : natural;
    procedure evt(s : natural) is
    begin target_sev <= std_logic_vector(to_unsigned(s, 4)); target_valid <= '1'; wait for CLK_P; target_valid <= '0'; end procedure;
    procedure alive_p is begin alive <= '1'; wait for CLK_P; alive <= '0'; wait for 2 * CLK_P; end procedure;
    procedure idle(n : natural) is begin wait for n * CLK_P; end procedure;
    procedure interval_ok(i : natural; msg : string) is
    begin
      assert t_log(i) - t_log(i - 1) >= HOLD and t_log(i) - t_log(i - 1) <= HOLD + 6
        report msg & ": step-down interval " & integer'image(t_log(i) - t_log(i - 1)) severity failure;
    end procedure;
  begin
    rst <= '1'; wait for 4 * CLK_P; rst <= '0'; wait for 3 * CLK_P;
    assert state = NORMAL and rail_mask = "0111" report "reset state" severity failure;

    -- A. escalate at once to BACKUP, then step down one level per HOLD
    evt(9); idle(4);
    assert state = BACKUP and rail_mask = "1011" report "A: backup rails" severity failure;
    idle(4 * HOLD);
    assert n_chg = 4 report "A: expected 4 state changes, got " & integer'image(n_chg) severity failure;
    assert st_log(0) = BACKUP and st_log(1) = ISOLATE and st_log(2) = WATCH and st_log(3) = NORMAL
      report "A: state sequence" severity failure;
    interval_ok(1, "A1"); interval_ok(2, "A2"); interval_ok(3, "A3");
    assert state = NORMAL and rail_mask = "0111" report "A: back to normal rails" severity failure;

    -- B. escalation is immediate, even upward in two steps
    evt(4); idle(4);
    assert state = ISOLATE and rail_mask = "0011" report "B: isolate rails" severity failure;
    evt(14); idle(4);
    assert state = SAFE and rail_mask = "0000" report "B: safe rails" severity failure;
    idle(3 * HOLD);                                   -- hold expired, no alive frames: SAFE must stay
    assert state = SAFE report "B: SAFE left without good frames" severity failure;
    alive_p; alive_p;
    assert state = SAFE report "B: SAFE left after 2 frames" severity failure;
    alive_p; idle(2);
    assert state = WATCH and rail_mask = "0111" report "B: SAFE not left after 3 frames" severity failure;
    idle(3 * HOLD);
    assert state = NORMAL report "B: no return to normal" severity failure;

    -- C. brain silent forces SAFE at once; one frame is not enough; silence restarts the count
    silent <= '1'; idle(4);
    assert state = SAFE and rail_mask = "0000" report "C: silent must force SAFE" severity failure;
    silent <= '0'; alive_p;
    assert state = SAFE report "C: one frame left SAFE" severity failure;
    alive_p; silent <= '1'; idle(5); silent <= '0'; alive_p;
    assert state = SAFE report "C: count was not restarted by silence" severity failure;
    alive_p; alive_p; idle(2);
    assert state = WATCH report "C: three frames after silence must leave SAFE" severity failure;
    idle(3 * HOLD);

    -- D. an event at the same level refreshes the hold timer
    evt(5); idle(40);
    evt(5); idle(40);
    assert state = ISOLATE report "D: refresh ignored" severity failure;
    idle(25);
    assert state = WATCH report "D: no step down after refreshed hold" severity failure;
    idle(3 * HOLD);

    -- E. a lower event does not escalate or refresh
    evt(9); idle(10); evt(2); idle(4);
    assert state = BACKUP report "E: lower event changed state" severity failure;
    idle(HOLD + 5);
    assert state = ISOLATE report "E: lower event must not refresh hold" severity failure;
    idle(4 * HOLD);

    -- G. SAFE entered by an event: three good frames inside the hold time do not release it
    evt(14); idle(4);
    assert state = SAFE report "G: not in SAFE" severity failure;
    alive_p; alive_p; alive_p;
    assert state = SAFE report "G: SAFE released before the hold time ended" severity failure;
    idle(HOLD + 5);
    assert state = WATCH report "G: SAFE not released after hold time with good frames" severity failure;
    idle(3 * HOLD);

    -- F. one state_changed pulse per change
    k := n_chg;
    evt(4); idle(4);
    assert n_chg = k + 1 report "F: expected exactly one state_changed pulse" severity failure;

    -- H. real watchdog timing: silent only falls one clock AFTER the first alive pulse.
    --    That first frame must still count, so three frames are enough.
    idle(4 * HOLD);
    silent <= '1'; idle(4);
    assert state = SAFE report "H: not in SAFE" severity failure;
    alive <= '1'; wait for CLK_P; silent <= '0'; alive <= '0'; wait for 2 * CLK_P;
    assert state = SAFE report "H: left SAFE after 1 frame" severity failure;
    alive_p;
    assert state = SAFE report "H: left SAFE after 2 frames" severity failure;
    alive_p; idle(2);
    assert state = WATCH report "H: first frame lost to the one-clock silent delay" severity failure;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
