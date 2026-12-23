library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity uart_rx is
    generic (
        CLK_FREQ  : integer := 100_000_000;
        BAUD_RATE : integer := 115_200
    );
    port (
        clk                : in std_logic;
        rst                : in std_logic;
        uart_rx            : in std_logic;
        uart_rx_byte       : out std_logic_vector(7 downto 0);
        uart_rx_byte_valid : out std_logic;
        uart_rx_error      : out std_logic
    );
end uart_rx;

architecture Behavioral of uart_rx is
    constant CLKS_PER_BIT : integer := CLK_FREQ / BAUD_RATE;

    type state_type is (
        IDLE,
        START_BIT,
        DATA_BITS,
        STOP_BIT
    );

    signal state_reg         : state_type;
    signal bit_index_counter : unsigned(3 downto 0);
    signal clk_count_reg     : unsigned(15 downto 0);
    signal rx_error_reg      : std_logic;
    signal rx_data_sr        : std_logic_vector(7 downto 0);

begin

    process (clk, rst)
    begin
        if rst = '1' then
            state_reg          <= IDLE;
            bit_index_counter  <= (others => '0');
            clk_count_reg      <= (others => '0');
            rx_data_sr         <= (others => '0');
            uart_rx_byte       <= (others => '0');
            uart_rx_byte_valid <= '0';
            rx_error_reg       <= '0';
        elsif rising_edge(clk) then
            -- Default values

            rx_error_reg <= '0';

            case state_reg is

                when IDLE =>
                    -- Reset counters when in IDLE
                    bit_index_counter  <= (others => '0');
                    clk_count_reg      <= (others => '0');
                    uart_rx_byte_valid <= '0';
                    if (uart_rx = '0') then
                        state_reg <= START_BIT;
                    end if;

                when START_BIT =>
                    if (clk_count_reg = (CLKS_PER_BIT/2) - 1) then
                        if (uart_rx = '0') then
                            clk_count_reg <= (others => '0');
                            state_reg     <= DATA_BITS;
                        else
                            state_reg <= IDLE;
                        end if;
                    else
                        clk_count_reg <= clk_count_reg + 1;
                    end if;

                when DATA_BITS =>
                    if (clk_count_reg = CLKS_PER_BIT - 1) then
                        -- Shift register: LSB first, so new bit goes to the correct position
                        rx_data_sr    <= uart_rx & rx_data_sr(7 downto 1);
                        clk_count_reg <= (others => '0');

                        if (bit_index_counter = 7) then
                            state_reg         <= STOP_BIT;
                            bit_index_counter <= (others => '0');
                        else
                            bit_index_counter <= bit_index_counter + 1;
                        end if;
                    else
                        clk_count_reg <= clk_count_reg + 1;
                    end if;

                when STOP_BIT =>
                    if (clk_count_reg = CLKS_PER_BIT - 1) then
                        if (uart_rx = '1') then
                            uart_rx_byte_valid <= '1';
                            uart_rx_byte       <= rx_data_sr; -- Output the stored data
                        else
                            rx_error_reg <= '1'; -- Framing error
                        end if;
                        state_reg <= IDLE;
                    else
                        clk_count_reg <= clk_count_reg + 1;
                    end if;

                when others =>
                    state_reg <= IDLE;
            end case;
        end if;
    end process;
    uart_rx_error <= rx_error_reg;

end Behavioral;