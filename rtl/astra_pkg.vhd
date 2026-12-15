library ieee;
use ieee.std_logic_1164.all;

package astra_pkg is
  constant SOF_ASSESS : std_logic_vector(7 downto 0) := x"A5";
  constant SOF_TELEM  : std_logic_vector(7 downto 0) := x"C3";
  constant SOF_STATUS : std_logic_vector(7 downto 0) := x"5A";
  constant CRC_POLY   : std_logic_vector(7 downto 0) := x"07";

  type state_t is (NORMAL, WATCH, ISOLATE, BACKUP, SAFE);

  function state_code(s : state_t) return std_logic_vector;
  function crc8_update(crc : std_logic_vector(7 downto 0);
                       data : std_logic_vector(7 downto 0)) return std_logic_vector;
end package;

package body astra_pkg is
  function state_code(s : state_t) return std_logic_vector is
  begin
    case s is
      when NORMAL  => return x"00";
      when WATCH   => return x"01";
      when ISOLATE => return x"02";
      when BACKUP  => return x"03";
      when SAFE    => return x"04";
    end case;
  end function;

  function crc8_update(crc : std_logic_vector(7 downto 0);
                       data : std_logic_vector(7 downto 0)) return std_logic_vector is
    variable c : std_logic_vector(7 downto 0) := crc xor data;
  begin
    for i in 0 to 7 loop
      if c(7) = '1' then
        c := (c(6 downto 0) & '0') xor CRC_POLY;
      else
        c := c(6 downto 0) & '0';
      end if;
    end loop;
    return c;
  end function;
end package body;
