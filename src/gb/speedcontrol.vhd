library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity speedcontrol is
   port
   (
      clk_sys     : in     std_logic;
      pause       : in     std_logic;
      speedup     : in     std_logic;
      speedsel    : in     std_logic_vector(1 downto 0) := "10"; -- pace while speedup is high: 00 = 2x, 01 = 3x, 1x = 0.5x (slow motion)
      cart_act    : in     std_logic;
      DMA_on      : in     std_logic;
      ce          : out    std_logic := '0';
      ce_2x       : buffer std_logic := '0';
      refresh     : out    std_logic := '0';
      ff_on       : out    std_logic := '0';
      slow_act    : in     std_logic := '0'; -- this access goes to a physical cartridge: give it time
      nolimit     : in     std_logic := '0'; -- fast forward runs as fast as it can (boot ROM), speedsel ignored
      hold        : in     std_logic := '0'  -- fast forward: no step while this is high (a slower memory is still reading)
   );
end entity;

architecture arch of speedcontrol is

   signal clkdiv           : unsigned(2 downto 0) := (others => '0'); 
                           
   signal cart_act_1       : std_logic := '0';
                           
   signal unpause_cnt      : integer range 0 to 15 := 0;    
   signal fastforward_cnt  : integer range 0 to 15 := 0;    
   
   signal refreshcnt       : integer range 0 to 127 := 0;
   signal sdram_busy       : integer range 0 to 31 := 0;

   -- Pacing: three credits per clk_sys; a ce_2x step costs six at 2x and four at 3x
   -- (normal speed would be twelve). Clocks lost to RAM access and refresh keep their
   -- credit, so the average stays at the chosen speed.
   signal ff_limit         : std_logic := '0';
   signal ff_cost          : integer range 4 to 6 := 6;
   signal ff_credit        : integer range 0 to 63 := 0;

   -- Slow motion stays in NORMAL, so RAM, refresh and a physical cartridge see ordinary
   -- cycles; the clock divider just stands still every other clock.
   signal slow_skip        : std_logic := '0';
   
   type tstate is
   (
      NORMAL,
      PAUSED,
      FASTFORWARDSTART,
      FASTFORWARD,
      FASTFORWARDEND,
      RAMACCESS
   );
   signal state : tstate := NORMAL;

begin

   process(clk_sys)
   begin
      if falling_edge(clk_sys) then
      
         ce          <= '0';
         ce_2x       <= '0';
         refresh     <= '0';
         
         cart_act_1  <= cart_act;

         if (state = FASTFORWARD or state = RAMACCESS) then
            if (ff_credit <= 45) then
               ff_credit <= ff_credit + 3;
            end if;
         else
            ff_credit <= 0;
         end if;
         
         -- follows the inputs, so a change (boot ROM ends while the button is held) applies at once
         ff_limit <= not nolimit;
         if (speedsel(0) = '1') then
            ff_cost <= 4;
         else
            ff_cost <= 6;
         end if;

         if (refreshcnt > 0) then
            refreshcnt <= refreshcnt - 1;
         end if;

         case (state) is
         
            when NORMAL =>
               if (pause = '1' and clkdiv = "111" and cart_act = '0') then
                  state       <= PAUSED;
                  unpause_cnt <= 0;
               elsif (speedup = '1' and speedsel(1) = '1' and slow_skip = '0') then
                  slow_skip <= '1';
               elsif (speedup = '1' and speedsel(1) = '0' and pause = '0' and DMA_on = '0' and clkdiv = "000") then
                  state           <= FASTFORWARDSTART;
                  fastforward_cnt <= 0;
               else
                  slow_skip <= '0';
                  clkdiv <= clkdiv + 1;
                  if (clkdiv = "000") then
                     ce <= '1';
                  end if;
                  if (clkdiv(1 downto 0) = "00") then
                     ce_2x    <= '1';
                  end if;
               end if;
               
            when PAUSED =>
               if (unpause_cnt = 0) then
                  refresh <= '1';
               end if;
               
               if (pause = '0') then
                  if (unpause_cnt = 15) then
                     state <= NORMAL;
                  else
                     unpause_cnt <= unpause_cnt + 1;
                  end if;
               end if;
               
            when FASTFORWARDSTART =>
               if (fastforward_cnt = 15) then
                  state <= FASTFORWARD;
                  ff_on <= '1';
               else
                  fastforward_cnt <= fastforward_cnt + 1;
               end if;

            when FASTFORWARD =>
               -- an access that begins is served first, also when fast forward is about to end:
               -- a physical cartridge gets its whole bus cycle while the CPU waits (core_top)
               if (cart_act = '1' and cart_act_1 = '0') then
                  state      <= RAMACCESS;
                  if (slow_act = '1') then
                     sdram_busy <= 28;
                  else
                     sdram_busy <= 1;
                  end if;
               elsif (pause = '1' or speedup = '0' or speedsel(1) = '1' or DMA_on = '1') then
                  state           <= FASTFORWARDEND;
                  fastforward_cnt <= 0;
                  if (clkdiv(0) = '1') then
                     clkdiv <= "100";
                  end if;
               elsif (cart_act = '0' and refreshcnt = 0) then
                  refreshcnt <= 127;
                  refresh    <= '1';
                  state      <= RAMACCESS;
                  sdram_busy <= 1;
               elsif (hold = '1') then
                  null;
               elsif (ff_limit = '0' or ff_credit >= ff_cost) then
                  clkdiv(0) <= not clkdiv(0);
                  if (clkdiv(0) = '0') then
                     ce      <= '1';
                  end if;
                  ce_2x   <= '1';
                  if (ff_credit >= ff_cost) then
                     ff_credit <= ff_credit + 3 - ff_cost; -- this clock's credit minus the step
                  end if;
               end if;
            
            when FASTFORWARDEND =>
               if (fastforward_cnt = 15) then
                  state <= NORMAL;
                  ff_on <= '0';
               else
                  fastforward_cnt <= fastforward_cnt + 1;
               end if;
               
            when RAMACCESS =>
               if (sdram_busy > 0) then
                  sdram_busy <= sdram_busy - 1;
               else
                  state <= FASTFORWARD;
               end if;
         
         end case;
         
      end if;
   end process;
   
   

end architecture;
