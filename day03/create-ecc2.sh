#!/bin/bash
set -euo pipefail

check_awscli() {
    # Running it also catches a broken or half-finished install
    if ! aws --version &> /dev/null; then
        echo "AWS CLI is missing or broken." >&2
        return 1
    fi
}

# The ( ) body runs in a subshell, so the cleanup trap stays inside this function
install_awscli() (
    echo "Installing AWS CLI v2..."

    sudo apt-get clean
    free_mb=$(df -Pm "$HOME" | awk 'NR==2 {print $4}')
    if (( free_mb < 1000 )); then
        echo "Only ${free_mb} MB free. Free up space or enlarge the volume." >&2
        exit 1
    fi

    sudo apt-get update -qq
    sudo apt-get install -y -qq curl unzip

    tmp_dir=$(mktemp -d -p "$HOME")
    trap 'rm -rf "$tmp_dir"' EXIT

    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "$tmp_dir/awscliv2.zip"
    unzip -q "$tmp_dir/awscliv2.zip" -d "$tmp_dir"

    # Remove any broken previous install
    sudo rm -rf /usr/local/aws-cli /usr/local/bin/aws /usr/local/bin/aws_completer
    sudo "$tmp_dir/aws/install"

    /usr/local/bin/aws --version
)

wait_for_instance() {
    local instance_id="$1"
    echo "Waiting for instance $instance_id to be in running state..."
    aws ec2 wait instance-running --instance-ids "$instance_id"
    echo "Instance $instance_id is now running."
}

create_ec2_instance() {
    local ami_id="$1"
    local instance_type="$2"
    local key_name="$3"
    local subnet_id="$4"
    local security_group_ids="$5"
    local instance_name="$6"
    local instance_id

    # $security_group_ids is unquoted so that multiple IDs are passed separately
    instance_id=$(aws ec2 run-instances \
        --image-id "$ami_id" \
        --instance-type "$instance_type" \
        --key-name "$key_name" \
        --subnet-id "$subnet_id" \
        --security-group-ids $security_group_ids \
        --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$instance_name}]" \
        --query 'Instances[0].InstanceId' \
        --output text)

    echo "Instance $instance_id created successfully."
    wait_for_instance "$instance_id"
}

main() {
    # ===== EDIT THESE VALUES =====
    export AWS_DEFAULT_REGION="ap-south-1"   # your region
    AMI_ID=""
    INSTANCE_TYPE="t2.micro"
    KEY_NAME=""
    SUBNET_ID=""
    SECURITY_GROUP_IDS=""                    # separate multiple IDs with spaces
    INSTANCE_NAME="Shell-Script-EC2-Demo"
    # =============================

    if ! check_awscli; then
        install_awscli
        hash -r
    fi

    if [[ -z "$AMI_ID" || -z "$KEY_NAME" || -z "$SUBNET_ID" || -z "$SECURITY_GROUP_IDS" ]]; then
        echo "Please fill in AMI_ID, KEY_NAME, SUBNET_ID and SECURITY_GROUP_IDS." >&2
        exit 1
    fi

    echo "Creating EC2 instance..."
    create_ec2_instance "$AMI_ID" "$INSTANCE_TYPE" "$KEY_NAME" "$SUBNET_ID" "$SECURITY_GROUP_IDS" "$INSTANCE_NAME"
    echo "EC2 instance creation completed."
}

main "$@"
