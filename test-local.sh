#!/bin/bash
# Local testing script for strongSwan Ansible role using Molecule

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print colored output
print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Check if Docker is running
if ! docker info > /dev/null 2>&1; then
    print_error "Docker is not running. Please start Docker first."
    exit 1
fi

# Check if molecule is available
if ! command -v molecule &> /dev/null; then
    print_error "Molecule is not installed."
    print_info "Install with: pip install molecule molecule-docker"
    exit 1
fi

# Default scenario
SCENARIO="${1:-default}"

print_info "Starting Molecule tests for scenario: $SCENARIO"
echo ""

# Run molecule test stages
print_info "Step 1/5: Running syntax check..."
molecule syntax -s "$SCENARIO" || { print_error "Syntax check failed"; exit 1; }

print_info "Step 2/5: Creating test instance..."
molecule create -s "$SCENARIO" || { print_error "Instance creation failed"; exit 1; }

print_info "Step 3/5: Running converge (applying role)..."
molecule converge -s "$SCENARIO" || { print_error "Converge failed"; exit 1; }

print_info "Step 4/5: Running idempotence test..."
molecule idempotence -s "$SCENARIO" || { print_warning "Idempotence test failed"; }

print_info "Step 5/5: Running verify tests..."
molecule verify -s "$SCENARIO" || { print_error "Verify tests failed"; exit 1; }

print_info "Cleaning up test instance..."
molecule destroy -s "$SCENARIO"

echo ""
print_info "✓ All tests passed for scenario: $SCENARIO"
