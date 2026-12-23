library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity uart_tx is
    generic (
        CLK_FREQ  : integer := 100_000_000;
        BAUD_RATE : integer := 115_200
    );
    port (
        clk           : in std_logic;
        rst           : in std_logic;
        uart_tx_byte  : in std_logic_vector(7 downto 0);
        uart_tx_start : in std_logic;
        uart_tx       : out std_logic;
        uart_tx_busy  : out std_logic

    );
end uart_tx;

architecture Behavioral of uart_tx is

    constant CLKS_PER_BIT : integer := CLK_FREQ / BAUD_RATE;

    signal shift_reg     : std_logic_vector(9 downto 0); -- start + 8 data + stop
    signal clk_count_reg : unsigned(31 downto 0);
    signal bit_count     : unsigned(3 downto 0);
    signal tx_line_reg   : std_logic := '1';
    signal tx_busy_reg   : std_logic := '0';

begin

    process (clk, rst)
    begin
        if rst = '1' then
            shift_reg     <= (others => '1');
            clk_count_reg <= (others => '0');
            bit_count     <= (others => '0');
            tx_line_reg   <= '1';
            tx_busy_reg   <= '0';

        elsif rising_edge(clk) then

            if tx_busy_reg = '0' then
                -- IDLE state
                tx_line_reg <= '1';

                if uart_tx_start = '1' then
                    -- Load shift register: LSB = start bit
                    shift_reg <= '1' & uart_tx_byte & '0';
                    --               ^      ^      ^
                    --               |      |      +-- start bit
                    --               |      +--------- data bits
                    --               +---------------- stop bit (idle = '1')

                    bit_count     <= (others => '0');
                    clk_count_reg <= (others => '0');
                    tx_busy_reg   <= '1';
                end if;

            else
                -- BUSY transmitting
                tx_line_reg <= shift_reg(0); -- output LSB

                if clk_count_reg = CLKS_PER_BIT - 1 then
                    clk_count_reg <= (others => '0');

                    -- Shift right
                    shift_reg <= '1' & shift_reg(9 downto 1);

                    if bit_count = 9 then
                        tx_busy_reg <= '0'; -- done
                    else
                        bit_count <= bit_count + 1;
                    end if;

                else
                    clk_count_reg <= clk_count_reg + 1;
                end if;

            end if;

        end if;
    end process;

    uart_tx      <= tx_line_reg;
    uart_tx_busy <= tx_busy_reg;

end Behavioral;