use starknet::ContractAddress;

// ---------- Interfaces (ABI) ----------

#[starknet::interface]
pub trait IBeroRegistryWrite<TContractState> {
    fn register_patient(ref self: TContractState, patient: ContractAddress);
    fn register_doctor(ref self: TContractState, doctor: ContractAddress);
    fn grant_access(ref self: TContractState, doctor: ContractAddress);
    fn revoke_access(ref self: TContractState, doctor: ContractAddress);
    fn add_record(
        ref self: TContractState,
        patient: ContractAddress,
        doc_hash: felt252
    ) -> u128;
}

#[starknet::interface]
pub trait IBeroRegistryRead<TContractState> {
    fn is_authorized(
        self: @TContractState,
        patient: ContractAddress,
        doctor: ContractAddress
    ) -> bool;

    fn get_next_record_id(self: @TContractState) -> u128;
}

// ---------- Contract ----------

#[starknet::contract]
mod BeroRegistry {
    use super::{IBeroRegistryWrite, IBeroRegistryRead};
    use starknet::{ContractAddress, get_caller_address, get_block_timestamp};
    use starknet::storage::{
        Map,
        StorageMapReadAccess,
        StorageMapWriteAccess,
        StoragePointerReadAccess,
        StoragePointerWriteAccess,
    };
    use core::integer::{u64, u128};

    // ----- Types -----

    #[derive(Copy, Drop, Serde, starknet::Store)]
    struct Record {
        patient: ContractAddress,
        doctor: ContractAddress,
        doc_hash: felt252,
        timestamp: u64,
    }

    // ----- Storage -----

    #[storage]
    struct Storage {
        // admin del sistema (puede registrar pacientes y doctores)
        admin: ContractAddress,

        // roles
        is_patient: Map<ContractAddress, bool>,
        is_doctor: Map<ContractAddress, bool>,

        // permisos patient -> doctor
        // key: (patient, doctor)
        access_grants: Map<(ContractAddress, ContractAddress), bool>,

        // registros médicos
        next_record_id: u128,
        records: Map<u128, Record>,
    }

    // ---------- Constructor (fuera del ABI) ----------

    #[constructor]
    fn constructor(ref self: ContractState, admin_: ContractAddress) {
        self.admin.write(admin_);
        self.next_record_id.write(0_u128);
    }

    // ---------- Write / mutating API ----------

    #[abi(embed_v0)]
    impl BeroRegistryWrite of IBeroRegistryWrite<ContractState> {
        fn register_patient(ref self: ContractState, patient: ContractAddress) {
            let caller = get_caller_address();
            let admin_address = self.admin.read();
            assert(caller == admin_address, 'NOT_ADMIN');

            // Map<ContractAddress, bool>
            self.is_patient.write(patient, true);
        }

        fn register_doctor(ref self: ContractState, doctor: ContractAddress) {
            let caller = get_caller_address();
            let admin_address = self.admin.read();
            assert(caller == admin_address, 'NOT_ADMIN');

            self.is_doctor.write(doctor, true);
        }

        fn grant_access(ref self: ContractState, doctor: ContractAddress) {
            let patient = get_caller_address();

            let is_p = self.is_patient.read(patient);
            let is_d = self.is_doctor.read(doctor);

            assert(is_p, 'NOT_PATIENT');
            assert(is_d, 'NOT_DOCTOR');

            self.access_grants.write((patient, doctor), true);
        }

        fn revoke_access(ref self: ContractState, doctor: ContractAddress) {
            let patient = get_caller_address();

            let is_p = self.is_patient.read(patient);
            assert(is_p, 'NOT_PATIENT');

            self.access_grants.write((patient, doctor), false);
        }

        fn add_record(
            ref self: ContractState,
            patient: ContractAddress,
            doc_hash: felt252
        ) -> u128 {
            let doctor = get_caller_address();

            let is_d = self.is_doctor.read(doctor);
            let is_p = self.is_patient.read(patient);

            assert(is_d, 'NOT_DOCTOR');
            assert(is_p, 'INVALID_PATIENT');

            let has_access = self.access_grants.read((patient, doctor));
            assert(has_access, 'NO_ACCESS');

            let id = self.next_record_id.read();
            let ts: u64 = get_block_timestamp();

            let rec = Record { patient, doctor, doc_hash, timestamp: ts };
            self.records.write(id, rec);
            self.next_record_id.write(id + 1_u128);

            id
        }
    }

    // ---------- Read / view-like API ----------

    #[abi(embed_v0)]
    impl BeroRegistryRead of IBeroRegistryRead<ContractState> {
        fn is_authorized(
            self: @ContractState,
            patient: ContractAddress,
            doctor: ContractAddress
        ) -> bool {
            self.access_grants.read((patient, doctor))
        }

        fn get_next_record_id(self: @ContractState) -> u128 {
            self.next_record_id.read()
        }
    }
}
