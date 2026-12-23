library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_to_rgmii_bridge is
    port (
        -- Reset
        rst_n : in std_logic;

        -- UART / Write Domain (Slow, e.g., 50MHz)
        uart_clk  : in std_logic;
        uart_data : in std_logic_vector(7 downto 0);
        uart_dv   : in std_logic; -- Data Valid

        -- RGMII / Read Domain (Fast, Must be 125MHz for 1Gbps)
        rgmii_clk : in std_logic;

        -- RGMII Interface Outputs (To Cyclone 10 Pins)
        rgmii_txd    : out std_logic_vector(3 downto 0);
        rgmii_tx_ctl : out std_logic;
        rgmii_txc    : out std_logic
    );
end entity;

architecture rtl of uart_to_rgmii_bridge is
    -- =========================================================================
    -- 2. SIGNALS
    -- =========================================================================

    -- Signals
    signal fifo_q     : std_logic_vector(7 downto 0);
    signal fifo_rdreq : std_logic;
    signal fifo_empty : std_logic;
    signal fifo_full  : std_logic;

    signal fifo_rdreq_d1 : std_logic;
    signal fifo_rdreq_d2 : std_logic;

    signal ethernet_data : std_logic_vector(7 downto 0);

    -- Timeout/Trigger Logic
    constant TIMEOUT_CYCLES : integer := 5000;

    signal idle_counter          : unsigned(15 downto 0);
    signal write_active          : std_logic := '0';
    signal packet_ready_t        : std_logic := '0';
    signal time_out_en           : std_logic := '0';
    signal time_out_en_sync_1    : std_logic := '0';
    signal time_out_en_sync_2    : std_logic := '0';
    signal time_out_en_sync_2_ff : std_logic := '0';
    signal time_out_en_occp      : std_logic := '0';
    -- CDC Signals
    --signal packet_ready_sync1, packet_ready_sync2, packet_ready_prev : std_logic := '0';
    signal start_read : std_logic;

    signal rdusedw : std_logic_vector(8 downto 0);

    -- Data Path Signals
    signal reading_active : std_logic := '0';
    signal ddrio_in_h     : std_logic_vector(3 downto 0);
    signal ddrio_in_l     : std_logic_vector(3 downto 0);

    signal tx_ctl_ddrio_in_h : std_logic := '0';
    signal tx_ctl_ddrio_in_l : std_logic := '0';

    signal tx_enable : std_logic := '0';
    signal aclr_sig  : std_logic;

begin
    -- Helper Assignments
    aclr_sig <= not rst_n;

    -- =========================================================================
    -- 3. FIFO INSTANTIATION
    -- =========================================================================
    uart_sync_fifo_inst : entity work.uart_sync_fifo
        port map(
            data    => uart_data,
            rdclk   => rgmii_clk,
            rdreq   => fifo_rdreq,
            wrclk   => uart_clk,
            wrreq   => uart_dv,
            q       => fifo_q,
            wrempty => fifo_empty,
            rdusedw => rdusedw,
            wrfull  => fifo_full
        );

    -- =============================================================
    -- WRITE SIDE: TIMEOUT TRIGGER
    -- =============================================================
    process (uart_clk, rst_n)
    begin
        if (rst_n = '1') then
            idle_counter <= (others => '0');
            write_active <= '0';
            time_out_en  <= '0';
        elsif rising_edge(uart_clk) then
            if (uart_dv = '1') then
                idle_counter <= (others => '0');
                write_active <= '1';
                time_out_en  <= '0';
            else
                write_active <= '0';
                if (idle_counter < TIMEOUT_CYCLES) then
                    if fifo_empty = '0' then
                        idle_counter <= idle_counter + 1;
                    end if;
                else
                    time_out_en <= '1';
                end if;
            end if;
        end if;
    end process;

    -- =============================================================
    -- READ SIDE: SYNC & CONTROL
    -- =============================================================
    process (rgmii_clk, rst_n)
    begin
        if rst_n = '1' then
            fifo_rdreq    <= '0';
            fifo_rdreq_d1 <= '0';
            fifo_rdreq_d2 <= '0';
            time_out_en_sync_1    <= '0';
            time_out_en_sync_2    <= '0';
            time_out_en_sync_2_ff <= '0';
            time_out_en_occp      <= '0';
            ethernet_data         <= (others => '0');
            tx_enable <= '0';

        elsif rising_edge(rgmii_clk) then
            time_out_en_sync_1    <= time_out_en;
            time_out_en_sync_2    <= time_out_en_sync_1;
            time_out_en_sync_2_ff <= time_out_en_sync_2;
            -- rising edge detector
            time_out_en_occp <= time_out_en_sync_2 and not(time_out_en_sync_2_ff);

            fifo_rdreq_d1 <= fifo_rdreq;
            fifo_rdreq_d2 <=fifo_rdreq_d1;
            if (time_out_en_occp = '1') then
                fifo_rdreq <= '1';
            elsif (unsigned(rdusedw) = 2) then
                fifo_rdreq <= '0';
            end if;

            if (fifo_rdreq_d1 = '1') then
                ethernet_data <= fifo_q;
            else
                ethernet_data <= (others => '0');
            end if;

            tx_enable <= fifo_rdreq_d1;

        end if;
    end process;
    -- =============================================================
    -- OUTPUT MAPPING (DDIO)
    -- =============================================================
    -- Map 8-bit FIFO byte into two 4-bit nibbles for the DDIO

    -- High Nibble (Bits 3:0) goes on Rising Edge (according to RGMII spec)
    ddrio_in_h <= ethernet_data(3 downto 0);
    -- Low Nibble (Bits 7:4) goes on Falling Edge
    ddrio_in_l <= ethernet_data(7 downto 4);

    -- Instantiate YOUR component
    u_rgmii_io : entity work.rgmii_ddrio
        port map(
            aclr     => rst_n,
            datain_h => ddrio_in_l,
            datain_l => ddrio_in_h,
            outclock => rgmii_clk,
            dataout  => rgmii_txd
        );

    tx_ctl_ddrio_inst : entity work.tx_ctl_ddrio
        port map(
            aclr        => rst_n,
            datain_h(0) => tx_enable,
            datain_l(0) => tx_enable,
            outclock    => rgmii_clk,
            dataout(0)  => rgmii_tx_ctl
        );
    -- Only connect the bottom 4 bits to output
    --rgmii_txd <= ddrio_out;
    rgmii_txc <= rgmii_clk;
end architecture;