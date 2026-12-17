// The picture table is from acouplet, used under its licence:
//
// MIT License
//
// Copyright (c) 2026 Meriç Bağlayan
// Copyright (c) 2026 Mohamed Emad
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

// Generated from the picture table in acouplet (MIT, https://github.com/baglayan/acouplet,
// Resources/SonyArtworkCatalog.json, verified 2026-11-06), a public snapshot of the model
// catalog Sony's own app uses. Speakers are left out. Each entry: the name a device reports,
// other names it may go by (model numbers), its type, and the picture of each colour on
// Sony's image server (https://hpc-image.data-gateway.seeds.services/<id>.png).
// The pictures themselves are Sony's and are not part of this repository.

extension ModelCatalog {
    static let all: [ModelCatalog.Model] = [
        Model("1000X THE COLLEXION", ["WH-1000XX"], .headphones, [0x00: "e477bc88-6a30-419a-ae8a-210d38f416b1", 0x01: "e477bc88-6a30-419a-ae8a-210d38f416b1", 0x02: "bd0464c3-14c6-481c-94ad-e0fb2c2b549a"]),
        Model("INZONE Buds", ["WF-G700N"], .earbuds, [0x00: "30e48f50-1854-43d3-81d9-b4fe9917063d", 0x01: "da73c771-4695-46d5-b744-e569bb3cdd30", 0x02: "3d0ebc41-9245-4565-bf20-95bcfe649757", 0x0E: "30e48f50-1854-43d3-81d9-b4fe9917063d"]),
        Model("INZONE H9 II", ["WH-G910N"], .headphones, [0x00: "2acb2089-dced-4eec-80db-e679dbaa9104", 0x01: "2acb2089-dced-4eec-80db-e679dbaa9104", 0x02: "22cc5dc8-b570-44a3-b121-6c6eee0e6d18", 0x0C: "cf069c59-9c5d-4d10-a6c8-4ed72471960f"]),
        Model("LinkBuds", ["WF-L900"], .earbuds, [0x00: "2e309fdb-c274-43d6-850b-35b269807504", 0x02: "2e309fdb-c274-43d6-850b-35b269807504", 0x09: "0db301f1-1a55-41d3-a255-08dad829f0a8"]),
        Model("LinkBuds Clip", ["WF-LC900"], .earbuds, [0x00: "264be38a-7367-4cfd-812e-50115663fa5b", 0x01: "264be38a-7367-4cfd-812e-50115663fa5b", 0x08: "99ae0a00-fe28-425a-90f0-4599ddecab5f", 0x0A: "d5e4fc47-f1a3-45fc-ac44-259bc77a0c1f", 0x0B: "2fc3cc62-a922-4b0c-b332-a11d677eba47", 0x0E: "8029e3d1-c8f5-4934-a65d-f5bfb9ba5335"]),
        Model("LinkBuds Fit", ["WF-LS910N"], .earbuds, [0x00: "2fb83182-4ac1-432f-8b59-74520ee2611e", 0x01: "2fb83182-4ac1-432f-8b59-74520ee2611e", 0x02: "0c85f05d-0e70-4762-84c2-bca24a32726e", 0x06: "ac298b91-4e74-4275-841c-688eda0c87fe", 0x08: "9795b46c-9283-4a6a-970c-ea66a525b4d3", 0x0E: "7de976af-ebfa-4d45-b178-c69ec4bd394b"]),
        Model("LinkBuds Open", ["WF-L910"], .earbuds, [0x00: "eeb73a46-5f33-4999-8bb9-818db1ef17b7", 0x01: "eeb73a46-5f33-4999-8bb9-818db1ef17b7", 0x02: "c72fb61e-dbee-42a8-9d7d-55993a0a72a3", 0x0E: "aceb1a29-700d-458c-8be3-e21968ca69a4"]),
        Model("LinkBuds S", ["WF-LS900N"], .earbuds, [0x00: "c3e8e3f3-e66f-4725-8f20-65fedcdb0e30", 0x01: "c3e8e3f3-e66f-4725-8f20-65fedcdb0e30", 0x02: "686e7f02-fb62-45ed-a9d2-6040be3779be", 0x05: "76e4e03e-b1ce-4449-b9d5-1ebe86db9371", 0x0B: "4eec68c7-6653-4c5a-8f90-5c9a8569ef69", 0x0E: "b4254dbd-f991-4c40-a46b-e8f3cc7fd5c5"]),
        Model("LinkBuds UC", ["WF-L900UC"], .earbuds, [0x00: "c457e1e6-eed4-4735-ac24-cd0f5dea6845", 0x09: "c457e1e6-eed4-4735-ac24-cd0f5dea6845"]),
        Model("MDR-XB950B1", [], .headphones, [0x00: "a51fccef-059b-4b42-8ad2-183dca40b9a3", 0x01: "a51fccef-059b-4b42-8ad2-183dca40b9a3", 0x04: "8b35274b-50a7-4bbe-a93d-a9db99843f76", 0x05: "9edd7cf4-1dcc-49ef-b660-ced762b2bb8e"]),
        Model("MDR-XB950N1", [], .headphones, [0x00: "3c01fa68-26cd-4acb-b0d4-ec4ff9a9a889", 0x01: "3c01fa68-26cd-4acb-b0d4-ec4ff9a9a889", 0x08: "c724d99e-874e-4ee8-a186-569722f2744d", 0x09: "0cf98cc0-6008-4e5a-aab8-dedb264415f5"]),
        Model("ULT WEAR", ["WH-ULT900N"], .headphones, [0x00: "a2c9308f-44db-4f22-96b2-d85f1df8821a", 0x01: "a2c9308f-44db-4f22-96b2-d85f1df8821a", 0x02: "66f174b8-4680-4fd3-99f5-73db83a628b2", 0x09: "6c4af94e-7ade-4c59-9959-81d4c5dc9dae"]),
        Model("WF-1000X", [], .earbuds, [0x00: "9782a224-00db-48e1-8913-b794cd1c8e70", 0x01: "9782a224-00db-48e1-8913-b794cd1c8e70", 0x0A: "f4b0b33b-d3b6-4df0-9f10-8a5d44dfd6c5"]),
        Model("WF-1000XM3", [], .earbuds, [0x00: "4357c544-a39a-4c45-8dd0-b75fa3db07d3", 0x01: "4357c544-a39a-4c45-8dd0-b75fa3db07d3", 0x03: "0fa64cf8-c69e-44da-8228-21d54897ed3e"]),
        Model("WF-1000XM4", [], .earbuds, [0x00: "91924b74-3e6a-43b4-9655-08020d513951", 0x01: "91924b74-3e6a-43b4-9655-08020d513951", 0x03: "b18c4427-ca71-4d3f-84f4-e328dc002ce3"]),
        Model("WF-1000XM5", [], .earbuds, [0x00: "b195e9ac-6901-442f-8dc9-e0d32c1de12d", 0x01: "b195e9ac-6901-442f-8dc9-e0d32c1de12d", 0x03: "ad387762-be02-4acc-a49b-819bb1e69771", 0x06: "338d6904-db3c-4cbe-87ed-d05f61b83399"]),
        Model("WF-1000XM6", [], .earbuds, [0x00: "428e2f01-b043-48aa-96bc-01a924dbe531", 0x01: "428e2f01-b043-48aa-96bc-01a924dbe531", 0x03: "d66b5c08-ef4e-4929-8025-ab63d7cf3bf7"]),
        Model("WF-C500", [], .earbuds, [0x00: "d47218b4-950a-44b5-91ec-a8ca675af615", 0x01: "d47218b4-950a-44b5-91ec-a8ca675af615", 0x02: "9a9faace-b0dc-4adf-a214-3d862544c7f6", 0x08: "821c5cf5-e087-497e-a8e5-0660fad836dc", 0x0C: "e68b9c49-5cab-46b3-a5c6-8a76d2b402e7"]),
        Model("WF-C510", [], .earbuds, [0x00: "ec4790f5-ed06-4a7f-bb44-646a3139a237", 0x01: "ec4790f5-ed06-4a7f-bb44-646a3139a237", 0x02: "10bda0d3-45af-47c5-a7e0-ee5cafa3d23a", 0x05: "13f82464-133c-465f-837d-54426a31ddd0", 0x07: "42f634a9-0aad-474c-a55b-7f1ca5e3f5fb"]),
        Model("WF-C700N", [], .earbuds, [0x00: "01701f9a-56b8-4c8c-aa63-671700d12c90", 0x01: "01701f9a-56b8-4c8c-aa63-671700d12c90", 0x02: "6e9048db-0915-4b15-ab44-ff2bd0b6747f", 0x08: "efe03989-592b-4473-9905-c0bb5825f9d4", 0x0E: "8d025ac4-8b99-4ac6-8e0f-eee94dbc18ae"]),
        Model("WF-C710N", [], .earbuds, [0x00: "7e1a6abd-b1f0-4504-a871-998e980c5b00", 0x01: "7e1a6abd-b1f0-4504-a871-998e980c5b00", 0x02: "86df950f-e51a-4526-9d1f-d80338cee459", 0x05: "27f47a6e-5b1d-40bd-b236-5594d0396db7", 0x06: "1cfb67fa-ac98-4de9-bf1d-7963a8ee9739"]),
        Model("WF-H800", [], .earbuds, [0x00: "26b0f7fc-7533-4a38-8149-2669cc7b2cb1", 0x01: "26b0f7fc-7533-4a38-8149-2669cc7b2cb1", 0x04: "c4ccc246-a875-4a13-a62e-8256f4d67f42", 0x05: "ea3a7a9d-8590-4062-933a-405faad90cd7", 0x08: "b2994e21-0524-4346-b7d7-a7a699265592", 0x0C: "1d88bdf2-23d1-4cdf-8c6c-9349ae5b0d92"]),
        Model("WF-SP700N", [], .earbuds, [0x00: "8671f9d6-8c44-4f28-95fe-a918530eed19", 0x01: "8671f9d6-8c44-4f28-95fe-a918530eed19", 0x02: "0733f031-bf52-439b-8c6f-46667b45f413", 0x05: "f366a839-a15a-4f24-9691-3b70d046d8b2", 0x06: "1aa9330f-7efb-4be1-a0cb-f35890af5f16", 0x07: "b09e75d1-28d5-47f3-8085-ed3cbf21ff5e"]),
        Model("WF-SP800N", [], .earbuds, [0x00: "0596b4ea-b189-4bd9-af19-5c4e97ed02fc", 0x01: "0596b4ea-b189-4bd9-af19-5c4e97ed02fc", 0x02: "180bc629-23ec-4250-bc08-bbbf09b87d3a", 0x05: "ba722b95-8dc7-465c-bfc6-cd6e98cd039c", 0x0C: "0c6a064e-0bbc-421e-babd-0c7a53caea44"]),
        Model("WF-SP900", [], .earbuds, [0x00: "7bf17dd9-d2bc-4440-a7cc-9fed0910fb93", 0x01: "7bf17dd9-d2bc-4440-a7cc-9fed0910fb93", 0x02: "4a46db78-dfff-4a17-9132-29be7bbbf331", 0x06: "f48da944-90ba-4983-b469-41cd77b0b2f3", 0x07: "1a65885d-818f-4ca5-b1d8-e3398b8d0efb"]),
        Model("WH-1000XM2", [], .headphones, [0x00: "23b6830a-cdaa-43f5-8ba4-d650b868f60a", 0x01: "23b6830a-cdaa-43f5-8ba4-d650b868f60a", 0x0A: "415f42ad-c4e1-4bf1-8b6f-a3657148eb0c"]),
        Model("WH-1000XM3", [], .headphones, [0x00: "dc832d01-d2a4-4c66-83c7-6708ef1e1749", 0x01: "dc832d01-d2a4-4c66-83c7-6708ef1e1749", 0x03: "0d84ce9f-cfea-4e35-9734-248942bcf80e"]),
        Model("WH-1000XM4", [], .headphones, [0x00: "8ea91f30-6237-4b4e-b261-f26a9d199cf7", 0x01: "8ea91f30-6237-4b4e-b261-f26a9d199cf7", 0x02: "4d9b1afb-44f6-40b1-941f-48275c019fe0", 0x03: "05fd2e73-d4ae-4329-850d-2ba2a5b1666f", 0x05: "47712ab8-1dff-4cd7-a193-c7f978cb74c3"]),
        Model("WH-1000XM4C", [], .headphones, [0x00: "954d6903-6b7f-4b36-95a3-f51397dca46e", 0x01: "954d6903-6b7f-4b36-95a3-f51397dca46e", 0x03: "dbcebac2-0682-496d-bb8a-f78834c0e102", 0x0E: "699246b5-c2e9-4379-9491-a470a2483bab"]),
        Model("WH-1000XM5", ["WH-1000XM5SA"], .headphones, [0x00: "4e2e1840-5028-461c-bacf-26e8b2bfc2a7", 0x01: "4e2e1840-5028-461c-bacf-26e8b2bfc2a7", 0x03: "3335266d-ede0-4431-a2cf-282a0b38a47a", 0x05: "0aff6c4e-b47d-479b-8ed0-096093d685e0", 0x06: "228d02e3-58fe-4158-9611-b38a919897db"]),
        Model("WH-1000XM6", [], .headphones, [0x00: "d02be2aa-7fc9-4a98-88ea-ec04984bf361", 0x01: "d02be2aa-7fc9-4a98-88ea-ec04984bf361", 0x03: "0ab368f2-cb51-4ce1-bb8b-9853efbd57ed", 0x05: "87744c8f-92d9-4f26-9f2f-5c88d37f9b86", 0x06: "781076da-9f9a-4604-9031-d69392fe5429", 0x08: "e21bed92-619f-4275-845c-0b9c8108198e", 0x0D: "2d906990-8623-4a79-be4b-5b493879c993"]),
        Model("WH-CH520", [], .headphones, [0x00: "2a5c0a58-65fe-4039-b281-232b7415dc43", 0x01: "2a5c0a58-65fe-4039-b281-232b7415dc43", 0x02: "42f72125-7fb7-48ae-b3f1-a48bb81737de", 0x05: "3944a2df-4ca9-4b78-92a2-0ae78121685f", 0x06: "bb04b6c0-c5a7-429e-afad-217c6402cbde", 0x07: "b6068258-acff-4e36-a5c3-47176752e58c", 0x0B: "84e1a8a6-0174-4ab7-84fa-496175d5f9e5"]),
        Model("WH-CH530 series", ["WH-CH530", "WH-CH535"], .headphones, [0x00: "fe29c151-29f4-49b7-a35a-c95d305f1ac6", 0x01: "fe29c151-29f4-49b7-a35a-c95d305f1ac6", 0x02: "ad4bf089-666c-45ef-98f8-749822cfe715", 0x04: "dd7f208e-147d-415d-982e-70afd6a95329", 0x05: "8264f680-c4c7-4a1f-a665-fcc40e8b9722", 0x06: "73996b7f-0bea-4256-9203-ebf5d1161f20", 0x08: "ecc04cab-0285-4022-9272-2564e8eb0b42"]),
        Model("WH-CH700N", [], .headphones, [0x00: "c892e193-4aad-430c-b3ba-5c5e70de6cca", 0x01: "c892e193-4aad-430c-b3ba-5c5e70de6cca", 0x05: "7cc131a7-9491-4701-bf8b-2d34627aeb95", 0x09: "85810808-bf8e-4baa-8fd4-8c685cff33a4"]),
        Model("WH-CH720N", [], .headphones, [0x00: "c26f383f-79e9-4b97-84a3-29bb4007598d", 0x01: "c26f383f-79e9-4b97-84a3-29bb4007598d", 0x02: "a7b7dd05-0db7-49cd-bac2-66e3b4aef73a", 0x05: "5bd19958-cede-43f8-a0ea-27a9527dfd6c", 0x06: "7d72b6d5-6f48-481b-89c8-7d9f0f7a09d4"]),
        Model("WH-CH730N series", ["WH-CH730N", "WH-CH735N"], .headphones, [0x00: "2b9a45dc-f5b3-4a59-9ff9-04ccc5740568", 0x01: "2b9a45dc-f5b3-4a59-9ff9-04ccc5740568", 0x02: "6fc8a1f3-e78e-4268-bbb6-92950c37e0bd", 0x05: "4ee73137-33e2-4f0c-ad03-619cc344cf38", 0x06: "c89674c8-d74f-4a65-ac48-4cffd93984f8", 0x0B: "4077c1c6-5275-4294-9aed-43e000b76a1d"]),
        Model("WH-H800", [], .headphones, [0x00: "18670fd6-66a5-4ae5-a108-a67755517731", 0x01: "18670fd6-66a5-4ae5-a108-a67755517731", 0x04: "364c7ac8-57ef-40a7-817f-578c1e33082a", 0x05: "4081a4c7-8012-45de-a75d-8bbd11befd28", 0x08: "72a85af3-f7ad-40aa-8a0c-2a2cfa93764a", 0x0A: "ec60be6c-db62-4b2c-a9f3-adf8e750c7b2"]),
        Model("WH-H810", [], .headphones, [0x00: "8effc3ed-82c1-4d70-bdf8-d91d93beb8c8", 0x01: "8effc3ed-82c1-4d70-bdf8-d91d93beb8c8", 0x04: "fae710d6-6a26-4ce1-862b-3959ab2c4a20", 0x05: "4000d62c-dc44-4027-907e-c412772221dc", 0x08: "85e91d0f-3dbb-4963-bf5a-5c67ce423c1e", 0x0C: "5844c29f-772b-4eb3-9e25-f97a4b2a4905"]),
        Model("WH-H900N", [], .headphones, [0x00: "8ccf177f-a10a-4794-b29d-be64ccec5240", 0x01: "8ccf177f-a10a-4794-b29d-be64ccec5240", 0x04: "5f7e5010-6577-4fed-bc22-2ec753e1b500", 0x05: "d05fb20e-a19d-451c-9d07-caa88c5f6725", 0x08: "2711e699-da1c-493f-bfb4-15256d0704ce", 0x0A: "0f336ad1-1794-4277-b792-a560b077de1d"]),
        Model("WH-H910N", [], .headphones, [0x00: "1a780a62-74bf-4754-b6a4-dfe7f2c2c19c", 0x01: "1a780a62-74bf-4754-b6a4-dfe7f2c2c19c", 0x04: "eecb8a0a-7fe7-477d-9d4e-fe914ae31cdb", 0x05: "322e4080-5aa8-4cda-a110-8419226cdddf", 0x08: "984392e2-55a2-458c-b752-6f9dfbfefcc7", 0x0C: "b8a93a51-c575-43b4-9e7d-543f9e3aa5b5"]),
        Model("WH-XB700", [], .headphones, [0x00: "bf6dede3-d31d-419b-92e7-1d2109f48f68", 0x01: "bf6dede3-d31d-419b-92e7-1d2109f48f68", 0x05: "cb47a2f6-aa04-4a86-a9ff-92a78983f05a"]),
        Model("WH-XB900N", [], .headphones, [0x00: "899244b6-aee4-4d87-b287-fae964dba1f1", 0x01: "899244b6-aee4-4d87-b287-fae964dba1f1", 0x05: "29edc443-8e5d-44bc-b0e7-a1093a9d484c", 0x09: "3ffae6bd-790f-4e46-9287-e4256d673b8d"]),
        Model("WH-XB910N", [], .headphones, [0x00: "078b29ea-61e8-4c9c-a11f-e4eadb792036", 0x01: "078b29ea-61e8-4c9c-a11f-e4eadb792036", 0x05: "88bb9af8-b0de-495a-8c58-44da07c836eb", 0x09: "f1bdd893-0e2c-4f0d-a1da-6d688e3f2325"]),
        Model("WI-1000X", [], .neckband, [0x00: "837a98fd-ec11-4801-812b-2d3827f04ab3", 0x01: "837a98fd-ec11-4801-812b-2d3827f04ab3", 0x0A: "59a6b71a-2fd9-4246-813f-fee7bb01f91f"]),
        Model("WI-1000XM2", [], .neckband, [0x00: "6486bef9-9ebb-4223-97f9-bea90a3c5fed", 0x01: "6486bef9-9ebb-4223-97f9-bea90a3c5fed", 0x03: "65963067-6c91-4241-a0ab-3cf95b6b8802"]),
        Model("WI-C100", [], .neckband, [0x00: "06e0432c-d063-426a-9fd4-4fa8897e4b6a", 0x01: "06e0432c-d063-426a-9fd4-4fa8897e4b6a", 0x02: "6762de44-493b-4982-9d4a-1cc3964e4898", 0x05: "84f6c629-4fac-4bd0-a358-46ba4088518c", 0x0B: "d33b1ffb-f456-4772-9766-8cafcaca1e65"]),
        Model("WI-C600N", [], .neckband, [0x00: "5856a6ca-9d89-42f8-896a-34a652848858", 0x01: "5856a6ca-9d89-42f8-896a-34a652848858", 0x05: "e898b2a2-c421-40d0-8dcf-ae8159149846", 0x09: "cdec4347-d052-41de-a0ce-3d38d50e2bfa"]),
        Model("WI-H700", [], .neckband, [0x00: "3148c452-cbd0-4382-b07a-a640aa97f97f", 0x01: "3148c452-cbd0-4382-b07a-a640aa97f97f", 0x04: "a902b5c5-6d97-4bcd-900a-36265b0647d1", 0x05: "1f2dafe5-e957-4a2e-a40a-94c8d33ea2c8", 0x08: "436823d2-6bb0-48c3-90e2-8d4831e02e83", 0x0A: "295556ac-a542-45ad-a3fa-fec4598ac324"]),
        Model("WI-SP600N", [], .neckband, [0x00: "cce4a9a0-7388-457b-9428-3c3ea23d65ac", 0x01: "cce4a9a0-7388-457b-9428-3c3ea23d65ac", 0x02: "eb1adb9c-b7b4-4a97-a31b-077c44a1f21f", 0x05: "6ae26ce5-51f9-4168-bdc6-0a18f4ef38d7", 0x06: "0fdb929b-22f7-480e-9d91-1331c5c581f3", 0x07: "81a4d5de-0f4e-40aa-84e4-85e60dc54995"]),
    ]
}
