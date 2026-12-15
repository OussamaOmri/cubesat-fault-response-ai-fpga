library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.astra_pkg.all;

-- Level 0..4 = NORMAL, WATCH, ISOLATE, BACKUP, SAFE. The level of the target severity bucket is taken at once.
-- Step-down is one level per HOLD_CLKS without an event at or above the current level.
-- silent forces SAFE, except in the clock of an alive pulse (silent falls one clock after alive). SAFE is left (to WATCH) only when silent is low, the hold timer is 0 and
-- GOOD_TO_LEAVE_SAFE alive pulses were counted since the last silence or SAFE entry.
entity action_fsm is
  generic (HOLD_CLKS : positive := 5_000_000; GOOD_TO_LEAVE_SAFE : positive := 3);
  port (
    clk, rst      : in  std_logic;
    target_valid  : in  std_logic;
    target_sev    : in  std_logic_vector(3 downto 0);
    silent        : in  std_logic;
    alive         : in  std_logic;
    state         : out state_t;
    rail_mask     : out std_logic_vector(3 downto 0);
    state_changed : out std_logic
  );
end;

architecture rtl of action_fsm is
  signal lvl  : natural range 0 to 4 := 0;
  signal hold : natural range 0 to HOLD_CLKS := 0;
  signal good : natural range 0 to GOOD_TO_LEAVE_SAFE := 0;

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
  with lvl select state <=
    NORMAL  when 0,
    WATCH   when 1,
    ISOLATE when 2,
    BACKUP  when 3,
    SAFE    when others;

  with lvl select rail_mask <=
    "0111" when 0 | 1,
    "0011" when 2,
    "1011" when 3,
    "0000" when others;

  process (clk)
    variable nl : natural range 0 to 4;
    variable b  : natural range 0 to 4;
    variable ev : boolean;
    variable g  : natural range 0 to GOOD_TO_LEAVE_SAFE;
  begin
    if rising_edge(clk) then
      state_changed <= '0';
      if rst = '1' then
        lvl <= 0; hold <= 0; good <= 0;
      else
        nl := lvl;
        b  := bucket(to_integer(unsigned(target_sev)));
        ev := target_valid = '1' and b > 0;
        if silent = '1' and alive = '0' then
          nl := 4; good <= 0;
        else
          if ev then
            if b > nl then nl := b; end if;
            if b >= nl then hold <= HOLD_CLKS; end if;
          elsif hold > 0 then
            hold <= hold - 1;
          end if;

          if lvl = 4 then
            g := good;
            if alive = '1' and g < GOOD_TO_LEAVE_SAFE then g := g + 1; end if;
            if g >= GOOD_TO_LEAVE_SAFE and hold = 0 and not ev then
              nl := 1; good <= 0; hold <= HOLD_CLKS;
            else
              good <= g;
            end if;
          elsif lvl > 0 and hold = 0 and not ev then
            nl := lvl - 1;
            if nl > 0 then hold <= HOLD_CLKS; end if;
          end if;
        end if;
        if nl /= lvl then state_changed <= '1'; end if;
        lvl <= nl;
      end if;
    end if;
  end process;
end;
