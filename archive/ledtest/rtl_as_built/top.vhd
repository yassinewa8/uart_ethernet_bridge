library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity top is
    port (
        -- Clocks & Resets
        clk : in std_logic;
        rst : in std_logic;

        -- UART Interface
        uart_rx_pin : in std_logic;
        uart_tx_pin : out std_logic;

        -- LED Outputs
        led          : out std_logic;
        uart_led_xor : out std_logic;

        -- RGMII Interface
        rgmii_rxd    : in std_logic_vector(3 downto 0);
        rgmii_rx_ctl : in std_logic;
        rgmii_rxc    : in std_logic;

        rgmii_txd    : out std_logic_vector(3 downto 0);
        rgmii_tx_ctl : out std_logic;
        rgmii_txc    : out std_logic
    );
end top;

architecture Behavioral of top is

    ---------------------------------------------------------
    -- Constants
    ---------------------------------------------------------
    constant CLK_FREQ   : integer := 100_000_000; -- 100 MHz clock
    constant BLINK_FREQ : integer := 1;           -- 1 Hz blink
    constant UART_BAUD  : integer := 921_600;     -- UART baud rate

    constant COUNT_LIMIT : integer := CLK_FREQ / (2 * BLINK_FREQ);

    constant ASCII_2 : std_logic_vector(7 downto 0) := "00110010"; -- '2'
    constant ASCII_3 : std_logic_vector(7 downto 0) := "00110011"; -- '3'

    ---------------------------------------------------------
    -- Signals
    ---------------------------------------------------------
    -- Clocks & Resets
    signal clk_100mhz : std_logic;
    signal clk_125mhz : std_logic;
    signal reset      : std_logic;

    -- LED & Counters
    signal counter : unsigned(26 downto 0) := (others => '0');
    signal led_reg : std_logic             := '0';

    -- UART Signals
    signal uart_data         : std_logic_vector(7 downto 0) := (others => '0');
    signal uart_data_latched : std_logic_vector(7 downto 0) := (others => '0');
    signal uart_rx_valid     : std_logic                    := '0';

    -- Shift registers for synchronization and delay (Replaces d1, d2, d3, d4)
    signal uart_rx_sync  : std_logic_vector(1 downto 0) := (others => '0');
    signal uart_valid_sr : std_logic_vector(3 downto 0) := (others => '0');

    -- GMII/Ethernet Signals
    signal rx_data_clk   : std_logic;
    signal rx_data       : std_logic_vector(7 downto 0);
    signal rx_data_valid : std_logic;
    signal rx_data_err   : std_logic;

    signal sync_fifo_rd   : std_logic_vector(7 downto 0);
    signal sync_fifo_r_en : std_logic;

    signal sync_fifo_rdusedw : std_logic_vector(8 downto 0);

    signal read_counter      : unsigned(16 downto 0);
    signal sync_fifo_r_en_sr : std_logic_vector(7 downto 0);

    -- signal ethernet_byte  : std_logic_vector(7 downto 0); -- Removed: Unused signal

begin

    ---------------------------------------------------------
    -- Concurrent Assignments
    ---------------------------------------------------------
    -- Reset signal is active high (inverting the button)
    reset <= not rst;
    led   <= led_reg;

    ---------------------------------------------------------
    -- Component Instantiations
    ---------------------------------------------------------

    -- PLL for clock generation
    clk_pll : entity work.pll_test
        port map(
            areset => reset,
            inclk0 => clk,
            c0     => clk_100mhz,
            c1     => clk_125mhz
        );

    ---------------------------------------------------------      
    -- UART Receiver
    ---------------------------------------------------------
    uart_receiver_inst : entity work.uart_rx
        generic map(
            CLK_FREQ  => CLK_FREQ,
            BAUD_RATE => UART_BAUD
        )
        port map(
            clk                => clk_100mhz,
            rst                => reset,
            uart_rx            => uart_rx_sync(1),
            uart_rx_byte       => uart_data,
            uart_rx_byte_valid => uart_rx_valid,
            uart_rx_error      => open
        );

    ---------------------------------------------------------  
    -- UART Transmitter
    ---------------------------------------------------------
    uart_transmitter_inst : entity work.uart_tx
        generic map(
            CLK_FREQ  => CLK_FREQ,
            BAUD_RATE => UART_BAUD
        )
        port map(
            clk           => clk_100mhz,
            rst           => reset,
            uart_tx_byte  => sync_fifo_rd,         --uart_data_latched,
            uart_tx_start => sync_fifo_r_en_sr(7), --uart_valid_sr(2),
            uart_tx       => uart_tx_pin,
            uart_tx_busy  => open

        );

    ---------------------------------------------------------
    -- RGMII RX
    ---------------------------------------------------------
    u_rgmii_rx : entity work.rgmii_rx
        port map(
            rst          => reset,
            rgmii_rxc    => rgmii_rxc,
            rgmii_rxd    => rgmii_rxd,
            rgmii_rx_ctl => rgmii_rx_ctl,

            rx_data_clk   => rx_data_clk,
            rx_data       => rx_data,
            rx_data_valid => rx_data_valid,
            rx_data_err   => open
        );

    ---------------------------------------------------------
    -- UART sync fifo
    ---------------------------------------------------------
    uart_sync_fifo_inst : entity work.uart_sync_fifo
        port map(
            wrclk   => rx_data_clk,
            data    => rx_data,
            wrreq   => rx_data_valid,
            rdclk   => clk_100mhz,
            rdreq   => sync_fifo_r_en,
            q       => sync_fifo_rd,
            rdusedw => sync_fifo_rdusedw,
            wrempty => open,
            wrfull  => open
        );

    -- UART to RGMII Bridge
    -- uart_to_rgmii : entity work.uart_to_rgmii_bridge 
    --     port map (
    --         rst_n        => reset,       -- NOTE: See explanation below regarding this signal!
    --         uart_clk     => clk_100mhz,
    --         uart_data    => uart_data,
    --         uart_dv      => uart_rx_valid,
    --         rgmii_clk    => clk_125mhz,
    --         rgmii_txd    => rgmii_txd,
    --         rgmii_tx_ctl => rgmii_tx_ctl,
    --         rgmii_txc    => rgmii_txc
    --     );

    ---------------------------------------------------------
    -- sync_reg_pr
    ---------------------------------------------------------
    -- 2 stage flip flop for synchronising the UART RX
    ---------------------------------------------------------
    sync_reg_pr : process (clk_100mhz, reset)
    begin
        if (reset = '1') then
            uart_rx_sync <= (others => '0');
        elsif rising_edge(clk_100mhz) then
            uart_rx_sync <= uart_rx_sync(0) & uart_rx_pin;
        end if;
    end process;

    ---------------------------------------------------------
    -- blink_led_pr
    ---------------------------------------------------------
    -- blinks the led as sign of programming
    ---------------------------------------------------------
    blink_led_pr : process (clk_100mhz, reset)
    begin
        if (reset = '1') then
            counter <= (others => '0');
            led_reg <= '0';
        elsif rising_edge(clk_100mhz) then
            if (counter = COUNT_LIMIT - 1) then
                counter <= (others => '0');
                led_reg <= not led_reg;
            else
                counter <= counter + 1;
            end if;

        end if;
    end process;

    ---------------------------------------------------------
    -- control_led_pr
    ---------------------------------------------------------
    control_led_pr : process (clk_100mhz, reset)
    begin
        if (reset = '1') then
            uart_data_latched <= (others => '0');
            uart_led_xor      <= '0';
            uart_valid_sr     <= (others => '0');
        elsif rising_edge(clk_100mhz) then
            uart_valid_sr <= uart_valid_sr(2 downto 0) & uart_rx_valid; -- 4-stage delay

            if (uart_rx_valid = '1') then
                uart_data_latched <= uart_data;
            end if;

            if (uart_data_latched = ASCII_2) then
                uart_led_xor <= '1';
            elsif (uart_data_latched = ASCII_3) then
                uart_led_xor <= '0';
            end if;

        end if;
    end process;

    ---------------------------------------------------------
    -- test
    ---------------------------------------------------------
    -- 
    ---------------------------------------------------------
    test : process (clk_100mhz, reset)
    begin
        if (reset = '1') then
            sync_fifo_r_en <= '0';
            read_counter   <= (others => '0');
        elsif rising_edge(clk_100mhz) then
            sync_fifo_r_en_sr <= sync_fifo_r_en_sr(6 downto 0) & sync_fifo_r_en;
            if (read_counter = 10_000) then
                read_counter <= (others => '0');
                if (unsigned(sync_fifo_rdusedw) > 0) then
                    sync_fifo_r_en <= '1';
                end if;
            else
                sync_fifo_r_en <= '0';
                read_counter   <= read_counter + 1;
            end if;

        end if;
    end process;

end Behavioral;