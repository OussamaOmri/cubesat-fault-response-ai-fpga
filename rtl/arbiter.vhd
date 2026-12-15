library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Combines reflex-guard trips and brain assessments into one target severity per event.
-- Severity buckets: 0 none, 1-3 watch, 4-7 isolate, 8-11 backup, 12-15 safe.
-- A model assessment only counts if severity >= 8 and risk >= RISK_THRESHOLD.
-- The latest event of each source stays "live" for AGREE_WINDOW_CLKS, so a guard trip and a model
-- alert a few samples apart still count as agreeing. Same bucket: max + 1 (cap 15).
-- Different buckets: the guard wins.
entity arbiter is
  generic (RISK_THRESHOLD : natural := 128; AGREE_WINDOW_CLKS : positive := 500_000_000);
  port (
    clk, rst     : in  std_logic;
    guard_trip   : in  std_logic;
    guard_sev    : in  std_logic_vector(3 downto 0);
    assess_valid : in  std_logic;
    assess_sev   : in  std_logic_vector(3 downto 0);
    assess_risk  : in  std_logic_vector(7 downto 0);
    target_valid : out std_logic;
    target_sev   : out std_logic_vector(3 downto 0) := (others => '0')
  );
end;

architecture rtl of arbiter is
  signal g_mem, m_mem : natural range 0 to 15 := 0;
  signal g_cnt, m_cnt : natural range 0 to AGREE_WINDOW_CLKS := 0;

  function bucket(s : natural) return natural is
  begin
    if s = 0 then return 0;
    elsif s <= 3 then return 1;
    elsif s <= 7 then return 2;
    elsif s <= 11 then return 3;
    else return 4;
    end if;
  end function;
begin
  process (clk)
    variable g_ev, m_ev, g_live, m_live : boolean;
    variable gs, ms, o : natural range 0 to 15;
  begin
    if rising_edge(clk) then
      target_valid <= '0';
      if rst = '1' then
        g_cnt <= 0; m_cnt <= 0;
      else
        g_ev := guard_trip = '1';
        m_ev := assess_valid = '1' and unsigned(assess_sev) >= 8 and unsigned(assess_risk) >= RISK_THRESHOLD;
        if g_ev then gs := to_integer(unsigned(guard_sev));  else gs := g_mem; end if;
        if m_ev then ms := to_integer(unsigned(assess_sev)); else ms := m_mem; end if;
        g_live := g_ev or g_cnt > 0;
        m_live := m_ev or m_cnt > 0;

        if g_ev then g_mem <= gs; g_cnt <= AGREE_WINDOW_CLKS; elsif g_cnt > 0 then g_cnt <= g_cnt - 1; end if;
        if m_ev then m_mem <= ms; m_cnt <= AGREE_WINDOW_CLKS; elsif m_cnt > 0 then m_cnt <= m_cnt - 1; end if;

        if g_ev or m_ev then
          if g_live and m_live then
            if bucket(gs) = bucket(ms) then
              if gs > ms then o := gs; else o := ms; end if;
              if o < 15 then o := o + 1; end if;
            else
              o := gs;
            end if;
          elsif g_live then
            o := gs;
          else
            o := ms;
          end if;
          target_valid <= '1';
          target_sev   <= std_logic_vector(to_unsigned(o, 4));
        end if;
      end if;
    end if;
  end process;
end;
