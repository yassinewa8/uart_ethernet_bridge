library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity rgmii_rx is
    port (
        -- Global Reset
        rst : in std_logic;

        -- RGMII Interface
        rgmii_rxc    : in std_logic;
        rgmii_rxd    : in std_logic_vector(3 downto 0);
        rgmii_rx_ctl : in std_logic;

        -- Internal Interface
        rx_data_clk   : out std_logic;
        rx_data       : out std_logic_vector(7 downto 0);
        rx_data_valid : out std_logic;
        rx_data_err   : out std_logic
    );
end entity;

architecture rtl of rgmii_rx is

    -- DDR outputs
    signal raw_data_h : std_logic_vector(3 downto 0);
    signal raw_data_l : std_logic_vector(3 downto 0);

    signal raw_ctl_h  : std_logic;
    signal raw_ctl_l  : std_logic;

    -- Registered (aligned) signals - Stage 1
    signal data_h_d : std_logic_vector(3 downto 0);
    signal data_l_d : std_logic_vector(3 downto 0);
    signal ctl_h_d  : std_logic;
    signal ctl_l_d  : std_logic;
    
    -- Registered signals - Stage 2
    signal data_l_dd : std_logic_vector(3 downto 0);
    signal data_h_dd : std_logic_vector(3 downto 0);
    signal ctl_l_dd  : std_logic; -- Added for alignment
    signal ctl_h_dd  : std_logic; -- Added for alignment
	 
	 signal rgmii_rxc_shifted : std_logic;
	 
	 signal pll_locked : std_logic;
    signal combined_rst : std_logic;

begin

    -- Pass clock through (Note: ensure this clock is phase-shifted if not using RGMII-ID)
    rx_data_clk <= rgmii_rxc_shifted;
	 
	 combined_rst <= rst or (not pll_locked);
	 
	 phase_shift_pll : entity work.rgmii_rx_clk
        port map(
            areset => rst,
            inclk0 => rgmii_rxc,
            c0     => rgmii_rxc_shifted,
				locked => pll_locked  -- <--- Add this port to your IP!
        );
	 
	 

    --------------------------------------------------------------------------
    -- DDR DATA CAPTURE
    --------------------------------------------------------------------------
    ddr_rxd_inst : entity work.ddr_rxd
        port map(
            aclr      => combined_rst,
            datain    => rgmii_rxd,
            inclock   => rgmii_rxc_shifted,
            dataout_h => raw_data_h,  -- rising edge
            dataout_l => raw_data_l   -- falling edge
        );

    --------------------------------------------------------------------------
    -- DDR CONTROL CAPTURE
    --------------------------------------------------------------------------
    ddr_ctl_inst : entity work.ddr_ctl
        port map(
            aclr         => combined_rst,
            datain(0)    => rgmii_rx_ctl,
            inclock      => rgmii_rxc_shifted,
            dataout_h(0) => raw_ctl_h,  -- RX_DV
            dataout_l(0) => raw_ctl_l   -- RX_DV XOR RX_ER
        );

    --------------------------------------------------------------------------
    -- ALIGN + REASSEMBLE
    --------------------------------------------------------------------------
    process(rgmii_rxc_shifted)
    begin
        if rising_edge(rgmii_rxc_shifted) then

            -- Stage 1
            data_h_d <= raw_data_h;
            data_l_d <= raw_data_l;
            ctl_h_d  <= raw_ctl_h;
            ctl_l_d  <= raw_ctl_l;

            -- Stage 2 (NOW FULLY SYMMETRIC)
            data_h_dd <= data_h_d;
            data_l_dd <= data_l_d;
            ctl_h_dd  <= ctl_h_d;
            ctl_l_dd  <= ctl_l_d;

            -- Byte reconstruction (correct order: falling_edge & rising_edge)
            rx_data <= data_h_dd & data_l_dd;

            -- Control (now delayed to match the data)
            rx_data_valid <= ctl_h_dd;
            rx_data_err   <= ctl_h_dd xor ctl_l_dd;

        end if;
    end process;

end architecture;