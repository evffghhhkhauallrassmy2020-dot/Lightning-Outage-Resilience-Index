# Lightning Outage Resilience Index

A parametric insurance system for grid outage coverage driven by lightning flash density and severity metrics.

## Overview

The Lightning Outage Resilience Index provides automated, blockchain-based parametric insurance coverage for electrical grid outages caused by lightning events. The system monitors real-time lightning activity and automatically triggers payouts when predefined thresholds are exceeded, eliminating the need for traditional claims processing.

## Architecture

This system consists of three interconnected smart contracts:

### 1. Lightning Oracle (`lightning-oracle.clar`)
- **Purpose**: Ingests and stores lightning event data from GLM (Global Lightning Mapper) and ground-based detection networks
- **Data Captured**:
  - Flash rate (strikes per minute)
  - Peak current intensity (kiloamperes)
  - Geographic coordinates
  - Timestamp of events
- **Functionality**: Provides verified lightning data to other contracts for decision-making

### 2. Asset Exposure (`asset-exposure.clar`)
- **Purpose**: Maps electrical grid infrastructure and vulnerability models
- **Key Features**:
  - Feeder topology overlay (transmission line mapping)
  - Fragility curves (vulnerability assessment based on lightning characteristics)
  - Asset registration and tracking
  - Exposure calculation based on proximity to lightning events
- **Functionality**: Determines which grid assets are at risk during lightning events

### 3. Outage Payouts (`outage-payouts.clar`)
- **Purpose**: Manages insurance policies and automated claim settlements
- **Key Features**:
  - Policy creation and premium collection
  - Feeder-specific threshold configuration
  - Automated payout triggers based on oracle data
  - Claims processing and fund distribution
- **Functionality**: Executes parametric payouts when conditions are met

## How It Works

1. **Data Ingestion**: The lightning oracle continuously receives lightning event data from external sources
2. **Risk Assessment**: Asset exposure contract evaluates which grid feeders are impacted based on lightning metrics and feeder fragility curves
3. **Automated Payouts**: When lightning metrics exceed feeder-specific thresholds, the payout contract automatically distributes funds to policyholders

## Use Cases

- **Utility Companies**: Protect revenue during weather-related outages
- **Industrial Facilities**: Hedge against production downtime from power interruptions
- **Data Centers**: Ensure continuity coverage for critical infrastructure
- **Agricultural Operations**: Safeguard against irrigation and climate control failures

## Technical Specifications

- **Blockchain**: Stacks (Bitcoin L2)
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Data Sources**: GLM satellite networks, ground-based lightning detection systems

## Benefits

- **Speed**: Instant payouts without claims adjudication
- **Transparency**: All contract logic visible on-chain
- **Trust**: Immutable execution based on objective data
- **Cost Efficiency**: Reduced administrative overhead
- **Accuracy**: Direct correlation between trigger events and payouts

## Development

### Prerequisites
- Clarinet CLI
- Node.js and npm
- Git

### Installation
```bash
git clone <repository-url>
cd Lightning-Outage-Resilience-Index
npm install
```

### Testing
```bash
clarinet test
```

### Contract Validation
```bash
clarinet check
```

## Contract Interactions

While the contracts are designed to operate independently without cross-contract calls, they work together through a common data flow:

1. Oracle updates lightning data
2. Asset exposure evaluates impact on specific feeders
3. Payout contract reads oracle data and triggers claims

## Security Considerations

- All contract functions include appropriate access controls
- Data validation ensures integrity of lightning metrics
- Payout thresholds are immutable once set
- Owner-only functions for critical administrative tasks

## Future Enhancements

- Multi-region support
- Historical data analytics
- Machine learning integration for improved fragility models
- Mobile application for policyholders
- Integration with additional weather data sources

## License

This project is provided as-is for educational and commercial purposes.

## Support

For questions or issues, please open a GitHub issue or contact the development team.
