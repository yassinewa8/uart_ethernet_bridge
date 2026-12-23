library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ledtest is
    Port ( 
        clk          : in  STD_LOGIC;           -- Input clock
        rst          : in  STD_LOGIC;           -- Reset button
        uart_rx_pin  : in  STD_LOGIC;
        uart_tx_pin  : out STD_LOGIC;
        led          : out STD_LOGIC;           -- Output LED
        uart_led_xor : out STD_LOGIC;
		  
		  
		  -- rgmii interface
		  
		  rgmii_rxd    : in std_logic_vector(3 downto 0);
        rgmii_rx_ctl : in std_logic;
        rgmii_rxc    : in std_logic;
		  
		  rgmii_txd    : out std_logic_vector(3 downto 0);
        rgmii_tx_ctl : out std_logic;
        rgmii_txc    : out std_logic
		  
		  
		  
		  
    );
end ledtest;

architecture Behavioral of ledtest is
    -- Constants
    constant CLK_FREQ    : integer := 100_000_000;  -- 100 MHz clock frequency
    constant BLINK_FREQ  : integer := 1;            -- 1 Hz blink frequency
    constant UART_BAUD   : integer := 921_600;      -- UART baud rate
    
    -- Calculate counter limit for 1Hz blinking
    constant COUNT_LIMIT : integer := CLK_FREQ / (2 * BLINK_FREQ);
    
    -- Signals
    signal counter           : unsigned(26 downto 0) := (others => '0');
    signal led_reg           : std_logic := '0';
    signal clk_100mhz        : std_logic;
    signal clk_125mhz        : std_logic;
    signal reset             : std_logic;
    
    -- UART signals
    signal uart_data         : std_logic_vector(7 downto 0) := (others => '0');
    signal uart_data_latched : std_logic_vector(7 downto 0) := (others => '0');
    signal uart_rx_valid     : std_logic := '0';
    signal uart_valid_d1     : std_logic := '0';
    signal uart_valid_d2     : std_logic := '0';
	 signal uart_valid_d3     : std_logic := '0';
    signal uart_valid_d4     : std_logic := '0';
	 
    signal uart_rx_pin_d1    : std_logic := '0';
    signal uart_rx_pin_d2    : std_logic := '0';
	 
	 signal ethernet_byte     :std_logic_vector(7 downto 0);
	 
	 
	 signal gmii_rxd_int : std_logic_vector(7 downto 0); -- 8-bit decoded data
    signal gmii_dv_int  : std_logic;                    -- Data Valid
    signal gmii_er_int  : std_logic;                    -- RX Error
    
    -- Constants for LED control
    constant ASCII_2 : std_logic_vector(7 downto 0) := "00110010"; -- '2'
    constant ASCII_3 : std_logic_vector(7 downto 0) := "00110011"; -- '3'

begin

    ---------------------------------------------------------
    -- Concurrent statements
    ---------------------------------------------------------
    -- Reset signal is active high, so invert the button
    reset <= not rst;
    
    -- Output assignments
    led <= led_reg;
    
    -- XOR LED control based on received data
    uart_led_xor <= '1' when uart_data_latched = ASCII_2 else
                    '0' when uart_data_latched = ASCII_3 else
                    uart_led_xor; -- Keep previous value

    ---------------------------------------------------------
    -- Component Instances
    ---------------------------------------------------------
	 
	 -- =========================================================================
    -- RGMII RX INSTANTIATION
    -- (Place this after the 'begin' keyword)
    -- =========================================================================
    u_rgmii_rx : entity work.rgmii_rx
    port map (
        -- Global Reset
        rst          => reset,            -- Connect to your system reset (active low)

        -- Physical Interface (Connect these to top-level FPGA ports)
        rgmii_rxc    => rgmii_rxc,        -- The Clock pin from the PHY
        rgmii_rxd    => rgmii_rxd,        -- The 4 Data pins from the PHY
        rgmii_rx_ctl => rgmii_rx_ctl,     -- The Control pin from the PHY

        -- Internal Logic Interface (Connect these to your MAC or logic)
        gmii_rxd     => gmii_rxd_int,     -- 8-bit Data (SDR, 125MHz)
        gmii_rx_dv   => gmii_dv_int,      -- Data Valid
        gmii_rx_er   => open              -- RX Error
    );
	 
	 
    ------------------------------------------------
    -- PLL for clock generation
	 ------------------------------------------------
    clk_pll : entity work.pll_test 
        port map (
            areset => reset,
            inclk0 => clk,
            c0     => clk_100mhz,
            c1     => clk_125mhz
        );
		  
    ------------------------------------------------
    -- UART Receiver instance
	 ------------------------------------------------
    uart_receiver_inst : entity work.uart_rx
        generic map (
            CLK_FREQ  => CLK_FREQ,
            BAUD_RATE => UART_BAUD
        )
        port map (
            clk      => clk_100mhz,
            rst      => reset,
            rx_line  => uart_rx_pin_d2,  -- Synchronized input
            rx_data  => uart_data,
            rx_valid => uart_rx_valid,
            rx_error => open
        );
		  
    ------------------------------------------------
    -- UART Transmitter instance
	 ------------------------------------------------
    uart_transmitter_inst : entity work.uart_tx
        generic map (
            CLK_FREQ  => CLK_FREQ,
            BAUD_RATE => UART_BAUD
        )
        port map (
            clk      => clk_100mhz,
            rst      => reset,
            tx_data  => gmii_rxd_int,             --uart_data,
            tx_start => gmii_dv_int,              --uart_valid_d4,   -- Delayed valid signal
            tx_busy  => open,
            tx_line  => uart_tx_pin
        );
		  
	 
	 ------------------------------------------------	  
	 -- 
	 ------------------------------------------------
	 uart_to_rgmii : entity work.uart_to_rgmii_bridge 
	 PORT MAP (
        -- Reset
        rst_n        => reset,
        -- UART / Write Domain (Slow, e.g., 50MHz)
        uart_clk     => clk_100mhz,
        uart_data    => uart_data,
        uart_dv      => uart_rx_valid,

        -- RGMII / Read Domain (Fast, Must be 125MHz for 1Gbps)
        rgmii_clk    => clk_125mhz,

        -- RGMII Interface Outputs (To Cyclone 10 Pins)
        rgmii_txd    => rgmii_txd,
        rgmii_tx_ctl => rgmii_tx_ctl,
        rgmii_txc    => rgmii_txc
		  );
    ---------------------------------------------------------
    -- Main Process
    ---------------------------------------------------------
    main_process : process(clk_100mhz, reset)
    begin
        if reset = '1' then
            -- Reset all registers
            counter           <= (others => '0');
            uart_data_latched <= (others => '0');
            led_reg           <= '0';
            uart_rx_pin_d1    <= '0';
            uart_rx_pin_d2    <= '0';
            uart_valid_d1     <= '0';
            uart_valid_d2     <= '0';
				uart_valid_d3     <= '0';
            uart_valid_d4     <= '0';
            
        elsif rising_edge(clk_100mhz) then
            -- Default assignments
            led_reg <= led_reg;  -- Maintain current state
            
            -------------------------------------------------
            -- Signal synchronization chains
            -------------------------------------------------
            -- Synchronize UART RX input (metastability protection)
            uart_rx_pin_d1 <= uart_rx_pin;
            uart_rx_pin_d2 <= uart_rx_pin_d1;
            
            -- Delay chain for UART valid signal
            uart_valid_d1 <= uart_rx_valid;
            uart_valid_d2 <= uart_valid_d1;
				uart_valid_d3 <= uart_valid_d2;
				uart_valid_d4 <= uart_valid_d3;
            
            -------------------------------------------------
            -- UART data latching
            -------------------------------------------------
            if (uart_rx_valid = '1') then
                uart_data_latched <= uart_data;
            end if;
            
            -------------------------------------------------
            -- LED blinking counter
            -------------------------------------------------
            if counter = COUNT_LIMIT - 1 then
                counter <= (others => '0');
                led_reg <= not led_reg;  -- Toggle LED
            else
                counter <= counter + 1;
            end if;
            
        end if;
    end process main_process;

end Behavioral;