# Unit 2 depends on unit 1, so `run-all` has to order them.
dependency "network" {
  config_path = "../network"

  mock_outputs = {
    cidr = "0.0.0.0/0"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {
  cidr = dependency.network.outputs.cidr
}
