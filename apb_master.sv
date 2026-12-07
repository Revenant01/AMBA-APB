`timescale 1ns/1ps

module apb_master #(
    parameter ADDR_WIDTH = 8,    //! Address bus width
    parameter DATA_WIDTH = 8     //! Data bus width
  ) (
    // Clock and Reset
    input  logic                   PCLK,       //! APB clock
    input  logic                   PRESETn,    //! Active-low reset

    // Control Signals
    input  logic                   transfer_i, //! Initiate transfer
    input  logic                   rw_i,       //! 1 = Write, 0 = Read

    // Write Data Interface
    input  logic [ADDR_WIDTH-1  :0]   PADDR_i,  //! Write address
    input  logic [DATA_WIDTH-1  :0]  PWDATA_i,  //! Write data
    input  logic [DATA_WIDTH/8-1:0]   PSTRB_i,  //! Write byte strobes

    // Read Data Interface
    input  logic [ADDR_WIDTH-1:0]  rd_addr_i,  //! Read address
    output logic [DATA_WIDTH-1:0]  rd_data_o,  //! Read data (captured from slave)
    output logic                   slverr_o,   //! PSLVERR of the last completed transfer

    // APB Slave Interface
    input  logic                    PREADY,     //! Slave ready signal
    input  logic [DATA_WIDTH-1:0]   PRDATA,     //! Read data from slave
    input  logic                    PSLVERR,    //! Slave error response
    output logic                    PSELx,       //! Peripheral select
    output logic                    PENABLE,    //! Transfer enable
    output logic                    PWRITE,     //! Write/Read control
    output logic [ADDR_WIDTH-1:0]   PADDR,      //! Address bus
    output logic [DATA_WIDTH-1:0]   PWDATA,     //! Write data bus
    output logic [DATA_WIDTH/8-1:0] PSTRB       //! Write strobes
  );

  //----------------------------------------------
  //! State Encoding
  //----------------------------------------------
  typedef enum logic [1:0] {
            IDLE   = 2'b01,
            SETUP  = 2'b10,
            ACCESS = 2'b11
          } apb_state_t;

  apb_state_t current_state, next_state;

  //----------------------------------------------
  //! Sequential State Transition Logic
  //----------------------------------------------
  always_ff @(posedge PCLK or negedge PRESETn)
  begin
    if (!PRESETn)
      current_state <= IDLE;
    else
      current_state <= next_state;
  end

  //----------------------------------------------
  //! Combinatorial Next-State Logic
  //----------------------------------------------
  always_comb
  begin
    next_state = current_state;
    case (current_state)
      IDLE:
      begin
        if (transfer_i)
          next_state = SETUP;
      end

      SETUP:
      begin
        next_state = ACCESS; // Always transition to ACCESS after SETUP
      end

      ACCESS:
      begin
        if (PREADY)
          next_state = IDLE; // Return to IDLE when slave is ready
      end 

      default:
        next_state = IDLE; // Handle undefined states
    endcase
  end

  //----------------------------------------------
  //! APB Control Signal Generation
  //----------------------------------------------
  always_ff @(posedge PCLK or negedge PRESETn)
  begin
    if (!PRESETn)
    begin
      PSELx    <= 1'b0;
      PENABLE  <= 1'b0;
      PWRITE   <= 1'b0;
      PADDR    <= {ADDR_WIDTH{1'b0}};
      PWDATA   <= {DATA_WIDTH{1'b0}};
      PSTRB    <= '0;
    end
    else
    begin
      case (next_state)
        IDLE:
        begin
          PSELx    <= 1'b0;
          PENABLE  <= 1'b0;
        end

        SETUP:
        begin
          // Latch the request in the same cycle transfer_i is seen
          PSELx    <= 1'b1;
          PENABLE  <= 1'b0;
          PWRITE   <= rw_i;
          PADDR    <= (rw_i) ? PADDR_i  : rd_addr_i;
          PWDATA   <= (rw_i) ? PWDATA_i : PWDATA;
          PSTRB    <= (rw_i) ? PSTRB_i  : '0;   // PSTRB must be low for reads
        end

        ACCESS:
        begin
          PENABLE  <= 1'b1;  // Assert PENABLE in ACCESS phase
        end

        default:
          ; // No change
      endcase
    end
  end

  //----------------------------------------------
  // Read Data Capture Logic
  //----------------------------------------------
  reg [DATA_WIDTH-1:0] rd_data_captured;

  always_ff @(posedge PCLK or negedge PRESETn)
  begin
    if (!PRESETn)
    begin
      rd_data_captured <= {DATA_WIDTH{1'b0}};
      slverr_o         <= 1'b0;
    end
    else if (current_state == ACCESS && PREADY)
    begin
      slverr_o <= PSLVERR;
      if (!PWRITE)
        rd_data_captured <= PRDATA; // Capture read data when the read completes
    end
  end

  assign rd_data_o = rd_data_captured;



  //----------------------------------------------
  // Assertions (For Simulation Debugging)
  //----------------------------------------------
  // synthesis translate_off
  always @(posedge PCLK)
  begin
    if (current_state == ACCESS && !PENABLE)
    begin
      $error("APB Protocol Violation: PENABLE not asserted in ACCESS state!");
    end
  end
  // synthesis translate_on

endmodule
