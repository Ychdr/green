function results = GML_based_EBM(data,nx,ny,nz,t)
% 更新时间：2022-10-14
% 编写软件：matlab R2021b
% 更多信息请关注B站：韭霖博士生

X = data(:,3:2+nx)';  % 投入

Y = data(:,3+nx:2+nx+ny)';  %期望产出

Z = data(:,3+nx+ny:2+nx+ny+nz)';  %非期望产出

m=size(X,1);
s=size(Y,1);
q=size(Z,1);
k = size(X,2);
n1 = k/t;
[beta_g, ~]=EBM_f(X,Y,Z);
EBM = beta_g;
beta_g=reshape(beta_g,n1,t);
XX=mat2cell(X,m,n1*ones(1,t));
YY=mat2cell(Y,s,n1*ones(1,t));
ZZ=mat2cell(Z,q,n1*ones(1,t));
for i=1:t
    XXX=XX{:,i};
    YYY=YY{:,i};
    ZZZ=ZZ{:,i};
    [beta(:,i), ~]=EBM_f(XXX,YYY,ZZZ);
end
results.eff = EBM;
GML=beta_g(:,2:t)./beta_g(:,1:t-1);
EC=beta(:,2:t)./beta(:,1:t-1);
TC=(beta_g(:,2:t).*beta(:,1:t-1))./(beta_g(:,1:t-1).*beta(:,2:t));
results.GML = reshape(GML,[],1);
results.EC = reshape(EC,[],1);
results.TC = reshape(TC,[],1);






